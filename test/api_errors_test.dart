import 'package:flutter_test/flutter_test.dart';
import 'package:mgov_apps/features/gov_connect/core/api_errors.dart';
import 'package:mgov_apps/features/gov_connect/core/api_service.dart';

ApiResponse fail(int? code, {dynamic message = 'Request failed', dynamic data}) => ApiResponse(
      success: false,
      message: message,
      data: data,
      statusCode: code,
    );

void main() {
  test('no status code means the network failed', () {
    final f = describeFailure(fail(null, message: 'Network error: SocketException'), what: 'survey');
    expect(f.kind, FailureKind.network);
    expect(f.canRetry, isTrue);
  });

  test('a timeout is reported as a timeout', () {
    final f = describeFailure(fail(null, message: 'Network error: TimeoutException after 0:00:30'), what: 'poll');
    expect(f.kind, FailureKind.timeout);
  });

  test('401 asks the user to log in again', () {
    final f = describeFailure(fail(401, data: {'detail': 'Given token not valid'}), what: 'survey');
    expect(f.kind, FailureKind.unauthorized);
    expect(f.canRetry, isFalse);
  });

  test('survey: repeat response (400) is "already submitted"', () {
    final f = describeFailure(
      fail(400, message: 'You already responded to this survey', data: {'success': false, 'message': 'You already responded to this survey'}),
      what: 'survey',
    );
    expect(f.kind, FailureKind.alreadySubmitted);
    expect(f.message, 'You have already responded to this survey.');
  });

  test('poll: the backend answers a repeat vote with 500; it is still "already voted"', () {
    final f = describeFailure(fail(500, data: {'success': false, 'message': 'Failed to submit vote'}), what: 'poll');
    expect(f.kind, FailureKind.alreadySubmitted);
    expect(f.message, 'You have already voted on this poll.');
  });

  test('survey: a 500 is a real server error that can be retried', () {
    final f = describeFailure(fail(500, data: {'message': 'Failed to submit survey response'}), what: 'survey');
    expect(f.kind, FailureKind.server);
    expect(f.canRetry, isTrue);
  });

  test('closed survey', () {
    final f = describeFailure(fail(400, data: {'message': 'Survey is not currently active'}), what: 'survey');
    expect(f.kind, FailureKind.closed);
    expect(f.message, 'This survey is no longer open.');
  });

  test('a validation map (errors: {responses: [...]}) is turned into text, not a crash', () {
    final f = describeFailure(
      fail(400, message: {'responses': ['Required question(s) not answered: 12.']}, data: {
        'errors': {'responses': ['Required question(s) not answered: 12.']}
      }),
      what: 'survey',
    );
    expect(f.kind, FailureKind.validation);
    expect(f.message, 'Required question(s) not answered: 12.');
  });

  test('404 and 403', () {
    expect(describeFailure(fail(404), what: 'poll').kind, FailureKind.notFound);
    expect(describeFailure(fail(403), what: 'poll').kind, FailureKind.forbidden);
  });

  test('an empty body still gives a readable sentence', () {
    final f = describeFailure(fail(418), what: 'survey');
    expect(f.message, isNotEmpty);
  });
}

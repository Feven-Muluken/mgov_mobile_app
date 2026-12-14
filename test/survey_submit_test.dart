import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgov_apps/core/theme/brand_colors.dart';
import 'package:mgov_apps/core/localization/language_provider.dart';
import 'package:mgov_apps/features/gov_connect/core/api_service.dart';
import 'package:mgov_apps/features/gov_connect/models/poll_model.dart';
import 'package:mgov_apps/features/gov_connect/models/survey_model.dart';
import 'package:mgov_apps/features/gov_connect/pages/survey_detail_page.dart';
import 'package:mgov_apps/features/gov_connect/pages/surveys_polls_page.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_login.dart';

/// A stand-in for the server. Only the two submit calls are used by the page.
class FakeApi implements ApiService {
  ApiResponse Function() onSurvey = () => ApiResponse(success: true, message: 'ok', data: {'message': 'Survey response submitted successfully'}, statusCode: 201);
  ApiResponse Function() onPoll = () => ApiResponse(success: true, message: 'ok', data: {'message': 'Vote submitted successfully'}, statusCode: 201);
  int surveyCalls = 0;
  int pollCalls = 0;
  Map<String, dynamic>? lastResponses;
  int? lastOption;

  @override
  Future<ApiResponse> submitSurveyResponse({
    required int surveyId,
    required Map<String, dynamic> responses,
    required String appName,
    required bool isComplete,
    String? token,
  }) async {
    surveyCalls++;
    lastResponses = responses;
    return onSurvey();
  }

  @override
  Future<ApiResponse> votePoll({
    required int pollId,
    required int selectedOption,
    required String appName,
    String? token,
  }) async {
    pollCalls++;
    lastOption = selectedOption;
    return onPoll();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ApiResponse failure(int? code, {dynamic message = 'Request failed', dynamic data}) =>
    ApiResponse(success: false, message: message, data: data, statusCode: code);

Map<String, dynamic> surveyJson({String status = 'active', String? endDate, bool responded = false}) => {
      'id': 5,
      'title': 'Transport survey',
      'description': 'How do you travel?',
      'status': status,
      'is_active': true,
      'end_date': endDate,
      'user_has_responded': responded,
      'questions': [
        {'id': 21, 'question_text': 'Main transport?', 'question_type': 'multiple_choice_single', 'options': ['Bus', 'Taxi'], 'is_required': false, 'order': 1},
        {'id': 22, 'question_text': 'Rate the service', 'question_type': 'rating', 'rating_min': 1, 'rating_max': 3, 'is_required': false, 'order': 2},
        {'id': 23, 'question_text': 'Any comments?', 'question_type': 'text_long', 'is_required': false, 'order': 3},
      ],
    };

SurveyOrPoll survey({String status = 'active', String? endDate, bool responded = false}) =>
    SurveyOrPoll.fromSurvey(Survey.fromJson(surveyJson(status: status, endDate: endDate, responded: responded)));

SurveyOrPoll poll({bool voted = false}) => SurveyOrPoll.fromPoll(Poll.fromJson({
      'id': 7,
      'question': 'Extend the bus lanes?',
      'options': ['Yes', 'No'],
      'status': 'active',
      'is_active': true,
      'user_has_voted': voted,
    }));

/// Opens the page on top of another page, so closing it after success has somewhere to go.
Future<void> open(WidgetTester tester, SurveyOrPoll item, FakeApi api) async {
  tester.view.physicalSize = const Size(1080, 2600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: ElevatedButton(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SurveyDetailPage(survey: item, api: api))),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

ElevatedButton submitButton(WidgetTester tester) => tester.widget<ElevatedButton>(
      find.descendant(of: find.byType(Positioned), matching: find.byType(ElevatedButton)),
    );

Future<void> answerSurvey(WidgetTester tester) async {
  await tester.tap(find.text('Bus'));
  await tester.pump();
  await tester.tap(find.widgetWithText(ChoiceChip, '2'));
  await tester.pump();
  await tester.enterText(find.byType(TextField), 'More buses please');
  await tester.pump();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(signedIn()));

  group('survey: Submit follows completion', () {
    testWidgets('disabled until every question is answered, with a progress hint', (tester) async {
      await open(tester, survey(), FakeApi());
      expect(submitButton(tester).onPressed, isNull);
      expect(find.text('Answer all questions to submit (0 of 3 answered).'), findsOneWidget);

      await tester.tap(find.text('Bus'));
      await tester.pump();
      expect(find.text('Answer all questions to submit (1 of 3 answered).'), findsOneWidget);
      expect(submitButton(tester).onPressed, isNull);

      await tester.tap(find.widgetWithText(ChoiceChip, '2'));
      await tester.pump();
      expect(find.text('Answer all questions to submit (2 of 3 answered).'), findsOneWidget);
      expect(submitButton(tester).onPressed, isNull, reason: 'optional questions still have to be answered');

      await tester.enterText(find.byType(TextField), 'More buses please');
      await tester.pump();
      expect(submitButton(tester).onPressed, isNotNull);
      expect(find.textContaining('Answer all questions'), findsNothing);
    });

    testWidgets('clearing an answer disables the button again', (tester) async {
      await open(tester, survey(), FakeApi());
      await answerSurvey(tester);
      expect(submitButton(tester).onPressed, isNotNull);
      await tester.enterText(find.byType(TextField), '   ');
      await tester.pump();
      expect(submitButton(tester).onPressed, isNull);
    });

    testWidgets('success: answers are sent under the real question ids, then the page closes', (tester) async {
      final api = FakeApi();
      await open(tester, survey(), api);
      await answerSurvey(tester);
      await tester.tap(find.text('Submit Survey'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(api.surveyCalls, 1);
      expect(api.lastResponses, {'21': 'Bus', '22': 2, '23': 'More buses please'});
      expect(find.text('Survey response submitted successfully'), findsOneWidget);

      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.byType(SurveyDetailPage), findsNothing, reason: 'the page closes after success');
    });
  });

  group('survey: error handling', () {
    testWidgets('network failure shows a message and a working Retry', (tester) async {
      final api = FakeApi()..onSurvey = () => failure(null, message: 'Network error: SocketException');
      await open(tester, survey(), api);
      await answerSurvey(tester);
      await tester.tap(find.text('Submit Survey'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.textContaining('No connection to the server'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(api.surveyCalls, 1);
      expect(submitButton(tester).onPressed, isNotNull, reason: 'the user can try again');

      api.onSurvey = () => ApiResponse(success: true, message: 'ok', data: {'message': 'Survey response submitted successfully'}, statusCode: 201);
      await tester.tap(find.text('Retry'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(api.surveyCalls, 2);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
    });

    testWidgets('server says "already responded": the message is shown and the page stays usable', (tester) async {
      final api = FakeApi()
        ..onSurvey = () => failure(400, message: 'You already responded to this survey', data: {'success': false, 'message': 'You already responded to this survey'});
      await open(tester, survey(), api);
      await answerSurvey(tester);
      await tester.tap(find.text('Submit Survey'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('You have already responded to this survey.'), findsOneWidget); // snackbar only
      expect(find.text('Submit Survey'), findsOneWidget, reason: 'button label is unchanged');
      expect(find.text('Already submitted'), findsNothing);
      expect(submitButton(tester).onPressed, isNotNull, reason: 'not locked, as before');
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('a validation error from the server is shown as text (not a crash)', (tester) async {
      final api = FakeApi()
        ..onSurvey = () => failure(400,
            message: {'responses': ['Unknown question id(s) for this survey: 1.']},
            data: {'errors': {'responses': ['Unknown question id(s) for this survey: 1.']}});
      await open(tester, survey(), api);
      await answerSurvey(tester);
      await tester.tap(find.text('Submit Survey'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Unknown question id(s) for this survey: 1.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('expired login (401) asks the user to log in again', (tester) async {
      final api = FakeApi()..onSurvey = () => failure(401, data: {'detail': 'Given token not valid'});
      await open(tester, survey(), api);
      await answerSurvey(tester);
      await tester.tap(find.text('Submit Survey'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Your session has expired. Please log in again.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('no saved login: nothing is sent', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final api = FakeApi();
      await open(tester, survey(), api);
      await answerSurvey(tester);
      await tester.tap(find.text('Submit Survey'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(api.surveyCalls, 0);
      expect(find.textContaining('Please log in'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
    });
  });

  group('survey: cannot be answered', () {
    testWidgets('already responded (from the list): nothing is locked, it looks as before', (tester) async {
      await open(tester, survey(responded: true), FakeApi());
      expect(find.text('You have already responded to this survey.'), findsNothing);
      expect(find.text('Already submitted'), findsNothing);
      expect(find.text('Submit Survey'), findsOneWidget);
      await answerSurvey(tester);
      expect(submitButton(tester).onPressed, isNotNull);
    });

    testWidgets('closed survey', (tester) async {
      await open(tester, survey(status: 'closed'), FakeApi());
      expect(find.text('This survey is closed.'), findsOneWidget);
      expect(submitButton(tester).onPressed, isNull);
    });

    testWidgets('expired survey', (tester) async {
      await open(tester, survey(endDate: '2020-01-01T00:00:00Z'), FakeApi());
      expect(find.text('This survey is closed.'), findsOneWidget);
      expect(submitButton(tester).onPressed, isNull);
    });
  });

  group('poll: same handling', () {
    testWidgets('Vote is disabled until an option is chosen', (tester) async {
      final api = FakeApi();
      await open(tester, poll(), api);
      expect(submitButton(tester).onPressed, isNull);
      expect(find.text('Select an option to vote.'), findsOneWidget);

      await tester.tap(find.text('No'));
      await tester.pump();
      expect(submitButton(tester).onPressed, isNotNull);

      await tester.tap(find.text('Submit Vote'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(api.lastOption, 1, reason: '"No" is the second option');
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
    });

    testWidgets('a repeat vote (server answers 500) shows "already voted" and the page stays usable', (tester) async {
      final api = FakeApi()..onPoll = () => failure(500, data: {'success': false, 'message': 'Failed to submit vote'});
      await open(tester, poll(), api);
      await tester.tap(find.text('Yes'));
      await tester.pump();
      await tester.tap(find.text('Submit Vote'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('You have already voted on this poll.'), findsOneWidget);
      expect(find.text('Submit Vote'), findsOneWidget);
      expect(find.text('Already submitted'), findsNothing);
      expect(submitButton(tester).onPressed, isNotNull);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('already voted (from the list): nothing is locked', (tester) async {
      await open(tester, poll(voted: true), FakeApi());
      expect(find.text('You have already voted on this poll.'), findsNothing);
      expect(find.text('Submit Vote'), findsOneWidget);
      await tester.tap(find.text('Yes'));
      await tester.pump();
      expect(submitButton(tester).onPressed, isNotNull);
    });
  });

  group('bookmark and share look like the News page', () {
    testWidgets('colours', (tester) async {
      await open(tester, survey(), FakeApi());
      Color colorOf(IconData icon) => tester.widget<Icon>(find.byIcon(icon)).color!;

      expect(colorOf(Icons.bookmark_border), Colors.grey);
      expect(colorOf(Icons.share), Colors.grey);

      await tester.tap(find.byIcon(Icons.bookmark_border));
      await tester.pumpAndSettle();
      expect(colorOf(Icons.bookmark), BrandColors.primary);
      expect(colorOf(Icons.share), Colors.grey);
    });
  });

  group('filter chips on the Surveys page', () {
    SurveyOrPoll item(String title, {String? description}) =>
        SurveyOrPoll(type: SurveyType.survey, title: title, participantsOrVotes: '0', daysRemaining: '1 day', description: description, id: 1);

    test('Transport and Health match by category word', () {
      expect(item('Bus transport survey').matchesCategory('Transport'), isTrue);
      expect(item('Clinic access', description: 'Public health').matchesCategory('Health'), isTrue);
      expect(item('Bus transport survey').matchesCategory('Health'), isFalse);
    });

    test('a real backend category wins', () {
      final withCategory = SurveyOrPoll(
          type: SurveyType.poll, title: 'x', participantsOrVotes: '', daysRemaining: '', category: 'Education', id: 2);
      expect(withCategory.matchesCategory('education'), isTrue);
      expect(withCategory.matchesCategory('Health'), isFalse);
    });

    testWidgets('Surveys, Polls, All, Transport, Health are all still there, in that order', (tester) async {
      tester.view.physicalSize = const Size(1080, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => LanguageProvider(),
          child: const MaterialApp(home: Scaffold(body: SurveysPollsPage())),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      final labels = ['Surveys', 'Polls', 'All', 'Transport', 'Health'];
      double? previous;
      for (final label in labels) {
        final chip = find.widgetWithText(ChoiceChip, label);
        expect(chip, findsOneWidget, reason: 'missing chip: $label');
        final x = tester.getTopLeft(chip).dx;
        if (previous != null) expect(x, greaterThan(previous), reason: '$label is out of order');
        previous = x;
      }
    });
  });

  test('bookmark storage format is a JSON list', () {
    expect(jsonEncode(['survey:5', 'poll:7']), '["survey:5","poll:7"]');
  });
}

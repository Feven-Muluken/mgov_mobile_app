import 'package:mgov_apps/features/gov_connect/core/api_service.dart';

/// What went wrong, in terms the screen can act on.
enum FailureKind {
  network,
  timeout,
  unauthorized,
  forbidden,
  notFound,
  alreadySubmitted,
  closed,
  validation,
  server,
  unknown,
}

class Failure {
  final FailureKind kind;
  final String message;
  const Failure(this.kind, this.message);

  /// Worth offering a "Retry" button.
  bool get canRetry =>
      kind == FailureKind.network || kind == FailureKind.timeout || kind == FailureKind.server;
}

/// Turns anything the backend (or the network) can answer into one readable sentence.
///
/// The backend reports errors in several shapes: `message` as text, `errors` as a map of
/// lists, `detail`, or a bare string. [what] is "survey" or "poll".
Failure describeFailure(ApiResponse response, {required String what}) {
  final text = _readableText(response);
  final lower = text.toLowerCase();
  final code = response.statusCode;

  // The request never reached the server, or the answer could not be read.
  if (code == null) {
    if (lower.contains('timeout') || lower.contains('timed out')) {
      return const Failure(FailureKind.timeout, 'The server took too long to respond. Please try again.');
    }
    return const Failure(
      FailureKind.network,
      'No connection to the server. Check your internet and try again.',
    );
  }

  if (code == 401 || lower.contains('token_not_valid') || lower.contains('credentials were not provided')) {
    return const Failure(FailureKind.unauthorized, 'Your session has expired. Please log in again.');
  }
  if (code == 403) {
    return Failure(FailureKind.forbidden, 'You are not allowed to do this $what.');
  }
  if (code == 404) {
    return Failure(FailureKind.notFound, 'This $what could not be found. It may have been removed.');
  }

  if (lower.contains('already')) {
    return Failure(
      FailureKind.alreadySubmitted,
      what == 'poll' ? 'You have already voted on this poll.' : 'You have already responded to this survey.',
    );
  }
  if (lower.contains('not currently active') || lower.contains('not active') || lower.contains('closed')) {
    return Failure(FailureKind.closed, 'This $what is no longer open.');
  }

  // The poll endpoint answers a repeat vote with a 500 instead of a 400.
  if (code == 500 && what == 'poll') {
    return const Failure(FailureKind.alreadySubmitted, 'You have already voted on this poll.');
  }
  if (code >= 500) {
    return const Failure(FailureKind.server, 'Something went wrong on the server. Please try again later.');
  }

  if (code == 400 || code == 422) {
    return Failure(FailureKind.validation, text.isEmpty ? 'Please check your answers and try again.' : text);
  }
  return Failure(FailureKind.unknown, text.isEmpty ? 'Something went wrong. Please try again.' : text);
}

/// Picks the most useful text out of message / errors / detail, whatever their type.
String _readableText(ApiResponse response) {
  final candidates = <dynamic>[response.message];
  final data = response.data;
  if (data is Map) {
    candidates.addAll([data['errors'], data['message'], data['detail'], data['error']]);
  }
  for (final candidate in candidates) {
    final text = _flatten(candidate);
    if (text.isNotEmpty && text != 'Request failed') return text;
  }
  return '';
}

String _flatten(dynamic value) {
  if (value == null) return '';
  if (value is String) return value.trim();
  if (value is List) {
    return value.map(_flatten).where((s) => s.isNotEmpty).join(' ');
  }
  if (value is Map) {
    return value.values.map(_flatten).where((s) => s.isNotEmpty).join(' ');
  }
  return value.toString();
}

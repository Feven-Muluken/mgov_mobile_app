import 'package:mgov_apps/core/localization/language_model.dart';
import 'package:mgov_apps/features/gov_connect/core/api_service.dart';

/// Rules for the account forms. Each returns the message to show under the
/// field, or null when the value is fine.
class AuthValidators {
  static final RegExp _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$');
  // What the backend (Django) accepts as a user name.
  static final RegExp _userName = RegExp(r'^[\p{L}\p{N}_.@+\-]+$', unicode: true);
  static final RegExp _special = RegExp(r'[^A-Za-z0-9\s]');

  static bool _blank(String? value) => value == null || value.trim().isEmpty;

  static String? requiredText(String? value, String message) => _blank(value) ? message : null;

  static String? email(String? value, LanguageStrings s, {bool optional = false}) {
    if (_blank(value)) return optional ? null : s.authEmailRequired;
    return _email.hasMatch(value!.trim()) ? null : s.validEmailAddress;
  }

  static String? newUserName(String? value, LanguageStrings s) {
    if (_blank(value)) return s.authUserNameRequired;
    final name = value!.trim();
    if (name.contains(RegExp(r'\s'))) return s.authUserNameNoSpaces;
    if (name.length > 150 || !_userName.hasMatch(name)) return s.authUserNameCharacters;
    return null;
  }

  /// "+251XXXXXXXXX" for any usual way of typing an Ethiopian mobile number,
  /// or null if it is not one.
  static String? normalizePhone(String value) {
    var digits = value.replaceAll(RegExp(r'[\s\-()]'), '');
    if (digits.startsWith('+251')) {
      digits = digits.substring(4);
    } else if (digits.startsWith('251') && digits.length == 12) {
      digits = digits.substring(3);
    } else if (digits.startsWith('0')) {
      digits = digits.substring(1);
    }
    return RegExp(r'^[79]\d{8}$').hasMatch(digits) ? '+251$digits' : null;
  }

  static String? phone(String? value, LanguageStrings s) {
    if (_blank(value)) return s.phoneNumberRequired;
    return normalizePhone(value!) == null ? s.authPhoneInvalid : null;
  }

  static String? loginPassword(String? value, LanguageStrings s) {
    if (_blank(value)) return s.passwordRequired;
    return value!.trim().length < 6 ? s.passwordMinLength : null;
  }

  static String? newPassword(String? value, LanguageStrings s) {
    if (_blank(value)) return s.passwordRequired;
    // The app sends passwords trimmed, so check what will really be sent.
    final password = value!.trim();
    if (password.length < 8) return s.authPasswordLength;
    if (!password.contains(RegExp(r'[A-Z]'))) return s.authPasswordUppercase;
    if (!password.contains(RegExp(r'[a-z]'))) return s.authPasswordLowercase;
    if (!password.contains(RegExp(r'\d'))) return s.authPasswordDigit;
    if (!password.contains(_special)) return s.authPasswordSpecial;
    return null;
  }

  static String? confirmPassword(String? value, String password, LanguageStrings s) {
    if (_blank(value)) return s.authConfirmRequired;
    return value!.trim() == password.trim() ? null : s.authPasswordsDoNotMatch;
  }
}

/// The server's complaints about single fields, e.g. {"username": "already exists"}.
Map<String, String> authFieldErrors(ApiResponse response) {
  final data = response.data;
  final errors = data is Map ? data['errors'] : null;
  if (errors is! Map) return const {};
  return {
    for (final entry in errors.entries)
      if (_text(entry.value).isNotEmpty) '${entry.key}': _text(entry.value),
  };
}

/// Translated sentence for a failed account-activation request (link or resend).
String activationFailureMessage(ApiResponse response, LanguageStrings s) {
  final data = response.data;
  switch (data is Map ? data['code'] : null) {
    case 'wrong_password':
      return s.authIncorrectPassword;
    case 'invalid_link':
      return s.authLinkExpired;
    case 'sms_failed':
      return s.authCodeCouldNotSend;
  }
  return authFailureMessage(response, s);
}

/// One readable sentence for a failed account request.
String authFailureMessage(ApiResponse response, LanguageStrings s, {String? onUnauthorized}) {
  final code = response.statusCode;
  if (code == null) {
    final raw = '${response.message}'.toLowerCase();
    return raw.contains('timeout') || raw.contains('timed out') ? s.authTimeout : s.authNoConnection;
  }
  if (code == 404) return s.authNotAvailable;
  if (code == 429) return s.authTooManyAttempts;
  // The server is fine but the SMS could not be delivered: say so, not "server error".
  if (response.data is Map && (response.data as Map)['code'] == 'sms_failed') {
    return s.authCodeCouldNotSend;
  }
  if (code >= 500) return s.authServerError;

  final data = response.data;
  if (code == 401) {
    final detail = data is Map ? _text(data['detail']) : '';
    // The backend explains how Google-only accounts must sign in.
    if (detail.contains('Google')) return detail;
    // Inactive account: the server sends a code, the app shows its own translated text.
    if (data is Map && data['code'] == 'account_not_active') {
      return data['verification_required'] == true ? s.authAccountNotActive : s.authAccountDeactivated;
    }
    return onUnauthorized ?? s.authWrongCredentials;
  }
  if (data is Map) {
    final fields = authFieldErrors(response);
    if (fields.isNotEmpty) return fields.values.join('\n');
    for (final key in ['errors', 'detail', 'error', 'message']) {
      final text = _text(data[key]);
      if (text.isNotEmpty) return text;
    }
  }
  return s.authSomethingWrong;
}

String _text(dynamic value) {
  if (value == null) return '';
  if (value is List) return value.map(_text).where((t) => t.isNotEmpty).join(' ');
  if (value is Map) return value.values.map(_text).where((t) => t.isNotEmpty).join(' ');
  return '$value'.trim();
}

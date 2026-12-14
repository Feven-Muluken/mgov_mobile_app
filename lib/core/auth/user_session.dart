import 'dart:convert';

import 'package:mgov_apps/core/utils/local_storage_stub.dart';

/// Who is using the app right now: a signed-in user or a guest.
class UserSession {
  /// The signed-in user's access token, or null for guests and logged-out users.
  static Future<String?> accessToken() async {
    if (await getFromLocalStorage('is_guest') == 'true') return null;
    final token = await getFromLocalStorage('access_token');
    return (token == null || token.isEmpty) ? null : token;
  }

  /// The signed-in user's id, read from the access token (falling back to the
  /// saved user data). Null for guests.
  static Future<String?> userId() async {
    final token = await accessToken();
    if (token == null) return null;
    return _idFromToken(token) ?? await _idFromUserData();
  }

  static Future<bool> isLoggedIn() async => await userId() != null;

  static Future<void> saveLogin({
    required String accessToken,
    required String refreshToken,
    required Object? user,
  }) async {
    await clear();
    await saveToLocalStorage('access_token', accessToken);
    await saveToLocalStorage('refresh_token', refreshToken);
    await saveToLocalStorage('user_data', jsonEncode(user));
  }

  /// Browse without an account. Any earlier user's login is removed first.
  static Future<void> startGuest() async {
    await clear();
    await saveToLocalStorage('is_guest', 'true');
  }

  /// Forget the login. Each user's bookmarks stay saved under their own id.
  static Future<void> clear() async {
    await removeFromLocalStorage('user_data');
    await removeFromLocalStorage('access_token');
    await removeFromLocalStorage('refresh_token');
    await removeFromLocalStorage('is_guest');
  }

  static String? _idFromToken(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return null;
      final payload = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))));
      return payload is Map ? payload['user_id']?.toString() : null;
    } on FormatException {
      return null;
    }
  }

  static Future<String?> _idFromUserData() async {
    try {
      final raw = await getFromLocalStorage('user_data');
      if (raw == null) return null;
      final user = jsonDecode(raw);
      return user is Map ? user['id']?.toString() : null;
    } on FormatException {
      return null;
    }
  }
}

/// Bookmarks belonging to the signed-in user only. Guests have none.
class UserBookmarks {
  static const String alerts = 'bookmarked_alerts';
  static const String news = 'bookmarked_news';
  static const String surveys = 'bookmarked_surveys';

  static String storageKey(String kind, String userId) => '$kind:user_$userId';

  static Future<List<String>> read(String kind) async {
    final userId = await UserSession.userId();
    if (userId == null) return [];
    return _readKey(storageKey(kind, userId));
  }

  /// Adds or removes [item]. Returns true if it is now saved, false if it was
  /// removed, and null (changing nothing) when nobody is signed in.
  static Future<bool?> toggle(String kind, String item) async {
    final userId = await UserSession.userId();
    if (userId == null) return null;
    final key = storageKey(kind, userId);
    final items = await _readKey(key);
    final nowSaved = !items.remove(item);
    if (nowSaved) items.add(item);
    await saveToLocalStorage(key, jsonEncode(items));
    return nowSaved;
  }

  static Future<List<String>> _readKey(String key) async {
    try {
      final raw = await getFromLocalStorage(key);
      if (raw == null || raw.isEmpty) return [];
      return List<String>.from(jsonDecode(raw));
    } on FormatException {
      return [];
    }
  }
}

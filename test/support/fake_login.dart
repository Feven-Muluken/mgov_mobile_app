import 'dart:convert';

/// A token shaped like the server's JWT, carrying only the user id.
String fakeToken(int userId) {
  String part(Map<String, Object> json) => base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  return '${part({'alg': 'HS256'})}.${part({'user_id': userId})}.signature';
}

/// SharedPreferences contents for a signed-in user.
Map<String, Object> signedIn([int userId = 1]) => {'access_token': fakeToken(userId)};

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mgov_apps/core/localization/language_provider.dart';
import 'package:mgov_apps/features/gov_connect/pages/notifications_page.dart';
import 'package:mgov_apps/features/gov_connect/pages/profile_page.dart';
import 'package:mgov_apps/modules/notifications/notification_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_login.dart';

/// A server holding two notifications: one unread, one already read.
class FakeServer {
  final List<Map<String, Object>> items = [
    {'id': 1, 'title': 'New one', 'message': 'Fresh', 'is_read': false},
    {'id': 2, 'title': 'Old one', 'message': 'Seen', 'is_read': true},
  ];
  String validToken = fakeToken(1);
  final List<String> paths = [];

  http.Client client() => MockClient((request) async {
        final path = request.url.path;
        paths.add(path);
        if (request.headers['Authorization'] != 'Bearer $validToken') {
          return http.Response(jsonEncode({'code': 'token_not_valid'}), 401);
        }
        if (path.endsWith('/1/read/')) items[0]['is_read'] = true;
        if (path.endsWith('/list/')) {
          final unread = items.where((n) => n['is_read'] == false).length;
          return http.Response(
              jsonEncode({'notifications': items, 'unread_count': unread}), 200);
        }
        return http.Response(jsonEncode({'message': 'ok'}), 200);
      });
}

void main() {
  late FakeServer server;

  setUp(() {
    server = FakeServer();
    SharedPreferences.setMockInitialValues(signedIn());
  });

  Future<void> run(WidgetTester tester, Future<void> Function() body) =>
      http.runWithClient(() async {
        await tester.pumpWidget(MaterialApp(
          navigatorKey: rootNavigatorKey,
          home: Scaffold(appBar: AppBar(actions: const [NotificationBell()])),
        ));
        await tester.pumpAndSettle();
        await body();
      }, server.client);

  testWidgets('the badge counts unread ones and disappears once they are read', (tester) async {
    await run(tester, () async {
      expect(find.text('1'), findsOneWidget);

      await tester.tap(find.byType(NotificationBell));
      await tester.pumpAndSettle();
      expect(find.text('New one'), findsOneWidget);
      expect(find.text('Old one'), findsOneWidget);

      await tester.tap(find.text('New one'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      expect(find.text('1'), findsNothing);
    });
  });

  testWidgets('a newly arrived push updates the badge', (tester) async {
    await run(tester, () async {
      server.items.add({'id': 3, 'title': 'Newer', 'message': 'Hi', 'is_read': false});
      NotificationService.notifyChanged();
      await tester.pumpAndSettle();
      expect(find.text('2'), findsOneWidget);
    });
  });

  testWidgets('tapping a push opens the list only once', (tester) async {
    await run(tester, () async {
      await openNotificationsPage();
      await tester.pumpAndSettle();
      await openNotificationsPage();
      await tester.pumpAndSettle();
      expect(find.byType(NotificationsPage), findsOneWidget);
      expect(find.text('Old one'), findsOneWidget);
    });
  });

  testWidgets('an expired login is reported and left as it is', (tester) async {
    server.validToken = 'expired-on-this-phone';
    await run(tester, () async {
      await tester.tap(find.byType(NotificationBell));
      await tester.pumpAndSettle();
      expect(find.text('Your session has expired. Please log in again.'), findsOneWidget);
      expect(server.paths.every((path) => path.endsWith('/notifications/list/')), isTrue);
      final saved = await SharedPreferences.getInstance();
      expect(saved.getString('access_token'), fakeToken(1));
    });
  });

  testWidgets('settings stay usable when the login has expired', (tester) async {
    server.validToken = 'expired-on-this-phone';
    tester.view.physicalSize = const Size(1080, 3600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await http.runWithClient(() async {
      await tester.pumpWidget(ChangeNotifierProvider(
        create: (_) => LanguageProvider(),
        child: const MaterialApp(home: SettingsPage()),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Your login has expired. Please log in again.'), findsOneWidget);
      expect(find.text('Log in'), findsOneWidget);
      expect(find.text('App Settings'), findsOneWidget);
      expect(find.text('Emergency Alerts'), findsOneWidget);
      expect(find.text('Logout'), findsOneWidget);
    }, server.client);
  });
}

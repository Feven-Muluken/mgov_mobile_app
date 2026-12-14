import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mgov_apps/core/localization/language_model.dart';
import 'package:mgov_apps/core/localization/language_provider.dart';
import 'package:mgov_apps/core/theme/brand_colors.dart';
import 'package:mgov_apps/features/gov_connect/core/auth_validators.dart';
import 'package:mgov_apps/features/gov_connect/pages/forget_password_page.dart';
import 'package:mgov_apps/features/gov_connect/pages/login_page.dart';
import 'package:mgov_apps/features/gov_connect/pages/password_reset_page.dart';
import 'package:mgov_apps/features/gov_connect/pages/register_page.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A server that always answers the same way, and records what it was sent.
/// A null status means it cannot be reached.
class FakeServer {
  FakeServer(this.status, [this.body = const <String, Object>{}, this.delay = Duration.zero]);

  final int? status;
  final Object body;
  final Duration delay;
  final List<Map<String, dynamic>> sent = [];

  http.Client client() => MockClient((request) async {
        sent.add(jsonDecode(request.body) as Map<String, dynamic>);
        await Future<void>.delayed(delay);
        if (status == null) throw http.ClientException('offline');
        return http.Response(jsonEncode(body), status!);
      });
}

/// A widget test whose requests all go to [server].
void serverTest(String name, FakeServer Function() server,
    Future<void> Function(WidgetTester tester, FakeServer server) body) {
  testWidgets(name, (tester) {
    final fake = server();
    return http.runWithClient(() => body(tester, fake), fake.client);
  });
}

final s = EnglishStrings();

Future<void> open(WidgetTester tester, Widget page, {Size size = const Size(390, 844)}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ChangeNotifierProvider(
    create: (_) => LanguageProvider(),
    child: MaterialApp.router(
      theme: BrandColors.theme,
      routerConfig: GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => page),
        for (final path in ['/login', '/home', '/register'])
          GoRoute(path: path, builder: (_, __) => Scaffold(body: Text('at $path'))),
      ]),
    ),
  ));
  await tester.pumpAndSettle();
}

Future<void> press(WidgetTester tester, String label) async {
  final button = find.widgetWithText(ElevatedButton, label);
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
}

void main() {
  group('rules', () {
    test('phone numbers are normalised, wrong ones rejected', () {
      for (final good in ['0912345678', '912345678', '+251912345678', '251912345678', '07 1234 5678']) {
        expect(AuthValidators.normalizePhone(good), startsWith('+251'), reason: good);
        expect(AuthValidators.normalizePhone(good), hasLength(13), reason: good);
      }
      for (final bad in ['', '12345', '0812345678', 'abcdefghij', '+2519123456789']) {
        expect(AuthValidators.normalizePhone(bad), isNull, reason: bad);
      }
    });

    test('new user names and passwords', () {
      expect(AuthValidators.newUserName('abebe.k', s), isNull);
      expect(AuthValidators.newUserName('አበበ', s), isNull);
      expect(AuthValidators.newUserName('Abebe Kebede', s), s.authUserNameNoSpaces);
      expect(AuthValidators.newUserName('a#b', s), s.authUserNameCharacters);
      expect(AuthValidators.newPassword('Passw0rd!', s), isNull);
      expect(AuthValidators.newPassword('password', s), s.authPasswordUppercase);
      expect(AuthValidators.newPassword('   ', s), s.passwordRequired);
    });
  });

  group('sign in', () {
    testWidgets('the guest button is visible without scrolling', (tester) async {
      await open(tester, const SignInPage());
      final guest = find.widgetWithText(OutlinedButton, s.continueAsGuest);
      expect(tester.getRect(guest).bottom, lessThanOrEqualTo(760));
    });

    serverTest('empty fields show messages and nothing is sent', () => FakeServer(200),
        (tester, api) async {
      await open(tester, const SignInPage());
      await press(tester, s.signin);
      expect(find.text(s.authUserNameRequired), findsOneWidget);
      expect(find.text(s.passwordRequired), findsOneWidget);
      expect(api.sent, isEmpty);
    });

    testWidgets('a wrong email is explained, and switching tabs clears it', (tester) async {
      await open(tester, const SignInPage());
      await tester.tap(find.text(s.email));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'abc');
      await press(tester, s.signin);
      expect(find.text(s.validEmailAddress), findsOneWidget);
      await tester.tap(find.text(s.phone));
      await tester.pumpAndSettle();
      expect(find.text(s.validEmailAddress), findsNothing);
    });

    for (final (status, body, message) in [
      (401, {'detail': 'Incorrect email or password.'}, s.authWrongCredentials),
      (null, <String, String>{}, s.authNoConnection),
      (500, <String, String>{}, s.authServerError),
    ]) {
      serverTest('server answer $status gives a readable message',
          () => FakeServer(status, body), (tester, api) async {
        await open(tester, const SignInPage());
        await tester.enterText(find.byType(TextFormField).at(0), 'abebe');
        await tester.enterText(find.byType(TextFormField).at(1), 'Passw0rd!');
        await press(tester, s.signin);
        expect(find.text(message), findsOneWidget);
        // The button is usable again.
        expect(find.widgetWithText(ElevatedButton, s.signin), findsOneWidget);
      });
    }

    serverTest('tapping twice sends only one request',
        () => FakeServer(500, const <String, Object>{}, const Duration(seconds: 1)),
        (tester, api) async {
      await open(tester, const SignInPage());
      await tester.enterText(find.byType(TextFormField).at(0), 'abebe');
      await tester.enterText(find.byType(TextFormField).at(1), 'Passw0rd!');
      final button = find.byType(ElevatedButton);
      await tester.tap(button);
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(button);
      await tester.pump(const Duration(seconds: 2));
      expect(api.sent, hasLength(1));
    });

    testWidgets('buttons react to the mouse', (tester) async {
      await open(tester, const SignInPage());
      final theme = BrandColors.theme;
      final overlay = theme.elevatedButtonTheme.style!.overlayColor!;
      expect(overlay.resolve({WidgetState.hovered}), isNotNull);
      expect(overlay.resolve({WidgetState.pressed}), isNotNull);
      expect(theme.outlinedButtonTheme.style!.overlayColor!.resolve({WidgetState.hovered}), isNotNull);
    });

    testWidgets('fits a small phone', (tester) async {
      await open(tester, const SignInPage(), size: const Size(320, 568));
      expect(tester.takeException(), isNull);
    });
  });

  group('sign up', () {
    Future<void> fill(WidgetTester tester) async {
      const values = ['abebe', 'Abebe', 'Kebede', '0912345678', '', 'Passw0rd!', 'Passw0rd!'];
      for (var i = 0; i < values.length; i++) {
        await tester.enterText(find.byType(TextFormField).at(i), values[i]);
      }
    }

    serverTest('empty form scrolls to the first problem', () => FakeServer(201),
        (tester, api) async {
      await open(tester, const SignUpPage());
      await press(tester, s.signup);
      expect(find.text(s.authUserNameRequired), findsOneWidget);
      expect(find.text(s.authFixFields), findsOneWidget);
      final first = tester.getRect(find.text(s.authUserNameRequired));
      expect(first.top, inInclusiveRange(0, 844));
      expect(api.sent, isEmpty);
    });

    serverTest(
        'the server complaint appears under its field until edited',
        () => FakeServer(400, {
              'message': 'Registration failed',
              'errors': {
                'username': ['A user with that username already exists.']
              }
            }), (tester, api) async {
      await open(tester, const SignUpPage());
      await fill(tester);
      await press(tester, s.signup);
      expect(api.sent.single['phone_number'], '+251912345678');
      final under = find.descendant(
          of: find.byType(TextFormField).first,
          matching: find.text('A user with that username already exists.'));
      expect(under, findsOneWidget);
      await tester.enterText(find.byType(TextFormField).first, 'abebe2');
      await tester.pumpAndSettle();
      expect(under, findsNothing);
      // And the form can be sent again.
      await press(tester, s.signup);
      expect(api.sent, hasLength(2));
    });
  });

  group('password screens', () {
    serverTest('wrong phone number is rejected before sending', () => FakeServer(200),
        (tester, api) async {
      await open(tester, const ForgetPasswordPage());
      await tester.enterText(find.byType(TextFormField), '12345');
      await press(tester, s.authSendCode);
      expect(find.text(s.authPhoneInvalid), findsOneWidget);
      expect(api.sent, isEmpty);
    });

    serverTest('a missing service is explained and no code is asked for',
        () => FakeServer(404), (tester, api) async {
      await open(tester, const ForgetPasswordPage());
      await tester.enterText(find.byType(TextFormField), '0912345678');
      await press(tester, s.authSendCode);
      expect(find.text(s.authNotAvailable), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
    });

    serverTest('an incomplete code is explained inside the dialog', () => FakeServer(200),
        (tester, api) async {
      await open(tester, const ForgetPasswordPage());
      await tester.enterText(find.byType(TextFormField), '0912345678');
      await press(tester, s.authSendCode);
      await tester.enterText(find.byType(TextField).last, '123');
      await press(tester, s.verify);
      expect(find.text(s.authCodeIncomplete), findsOneWidget);
      await tester.tap(find.text(s.authCancel));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });

    serverTest('passwords must match, and the language button translates the screen',
        () => FakeServer(200), (tester, api) async {
      await open(
          tester, const PasswordResetPage(phoneNumber: '+251912345678', otpCode: '123456'));
      expect(find.byIcon(Icons.language), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).at(0), 'Passw0rd!');
      await tester.enterText(find.byType(TextFormField).at(1), 'Passw0rd?');
      await press(tester, s.authConfirm);
      expect(find.text(s.authPasswordsDoNotMatch), findsOneWidget);
      expect(api.sent, isEmpty);
      await tester.tap(find.byIcon(Icons.language));
      await tester.pumpAndSettle();
      expect(find.text(AmharicStrings().authNewPassword), findsOneWidget);
    });

    serverTest('success returns to sign in', () => FakeServer(200), (tester, api) async {
      await open(
          tester, const PasswordResetPage(phoneNumber: '+251912345678', otpCode: '123456'));
      await tester.enterText(find.byType(TextFormField).at(0), 'Passw0rd!');
      await tester.enterText(find.byType(TextFormField).at(1), 'Passw0rd!');
      await tester.tap(find.byType(ElevatedButton));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('at /login'), findsOneWidget);
    });
  });
}

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgov_apps/core/auth/user_session.dart';
import 'package:mgov_apps/features/gov_connect/models/survey_model.dart';
import 'package:mgov_apps/features/gov_connect/pages/alert_detail_page.dart';
import 'package:mgov_apps/features/gov_connect/pages/alert_page.dart';
import 'package:mgov_apps/features/gov_connect/pages/news_detail_page.dart';
import 'package:mgov_apps/features/gov_connect/pages/news_page.dart';
import 'package:mgov_apps/features/gov_connect/pages/saved_content_page.dart';
import 'package:mgov_apps/features/gov_connect/pages/survey_detail_page.dart';
import 'package:mgov_apps/features/gov_connect/pages/surveys_polls_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_login.dart';

Future<void> logIn(int id) =>
    UserSession.saveLogin(accessToken: fakeToken(id), refreshToken: 'r', user: {'id': id});

Future<void> open(WidgetTester tester, Widget page) async {
  tester.view.physicalSize = const Size(1080, 2600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: page));
  await tester.pumpAndSettle();
}

Widget alertPage() => AlertDetailPage(
    alert: alertFromJson({'id': 1, 'title': 'Flood warning', 'alert_type': 'emergency'}));

Widget newsPage() => NewsDetailPage(article: newsFromJson({'id': 1, 'title': 'Road opened'}));

Widget surveyPage() => SurveyDetailPage(
    survey: SurveyOrPoll.fromSurvey(Survey.fromJson({
      'id': 5,
      'title': 'Transport survey',
      'description': 'How do you travel?',
      'status': 'active',
      'is_active': true,
      'questions': [],
    })));

void expectNoBookmarkButton() {
  expect(find.byIcon(Icons.bookmark_border), findsNothing);
  expect(find.byIcon(Icons.bookmark), findsNothing);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('each user has their own bookmarks', () {
    test('another account does not see them, and they return after logging in again', () async {
      await logIn(1);
      expect(await UserBookmarks.toggle(UserBookmarks.news, 'A'), isTrue);

      await UserSession.clear();
      await logIn(2);
      expect(await UserBookmarks.read(UserBookmarks.news), isEmpty);
      await UserBookmarks.toggle(UserBookmarks.news, 'B');

      await UserSession.clear();
      await logIn(1);
      expect(await UserBookmarks.read(UserBookmarks.news), ['A']);
    });

    test('bookmarks follow the user id when the token changes', () async {
      await logIn(1);
      await UserBookmarks.toggle(UserBookmarks.alerts, 'A');
      await UserSession.saveLogin(accessToken: '${fakeToken(1)}new', refreshToken: 'r2', user: {'id': 1});
      expect(await UserBookmarks.read(UserBookmarks.alerts), ['A']);
    });

    test('old shared bookmarks are not given to anyone', () async {
      SharedPreferences.setMockInitialValues({'bookmarked_news': jsonEncode(['Old'])});
      expect(await UserBookmarks.read(UserBookmarks.news), isEmpty);
      await logIn(1);
      expect(await UserBookmarks.read(UserBookmarks.news), isEmpty);
    });

    testWidgets('a signed-in user can bookmark an alert', (tester) async {
      await logIn(7);
      await open(tester, alertPage());
      await tester.tap(find.byIcon(Icons.bookmark_border));
      await tester.pumpAndSettle();
      expect(find.text('Alert bookmarked'), findsOneWidget);
      expect(await UserBookmarks.read(UserBookmarks.alerts), ['Flood warning']);
    });

    testWidgets('a signed-in user can bookmark news', (tester) async {
      await logIn(7);
      await open(tester, newsPage());
      await tester.tap(find.byIcon(Icons.bookmark_border));
      await tester.pumpAndSettle();
      expect(await UserBookmarks.read(UserBookmarks.news), ['Road opened']);
    });
  });

  group('guests', () {
    setUp(() => UserSession.startGuest());

    test('cannot read or save bookmarks', () async {
      await UserSession.startGuest();
      expect(await UserBookmarks.toggle(UserBookmarks.news, 'A'), isNull);
      expect(await UserBookmarks.read(UserBookmarks.news), isEmpty);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), {'is_guest'});
    });

    test('continuing as guest removes the earlier login', () async {
      await logIn(1);
      await UserSession.startGuest();
      expect(await UserSession.accessToken(), isNull);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('refresh_token'), isNull);
    });

    for (final entry in {'alert': alertPage, 'news': newsPage, 'survey': surveyPage}.entries) {
      testWidgets('see no bookmark button on ${entry.key} detail', (tester) async {
        await UserSession.startGuest();
        await open(tester, entry.value());
        expectNoBookmarkButton();
        expect(find.byIcon(Icons.share), findsOneWidget);
      });
    }

    testWidgets('are asked to log in on the saved content page', (tester) async {
      await UserSession.startGuest();
      await open(tester, const SavedContentPage());
      expect(find.text('Please log in to see your saved content.'), findsOneWidget);
    });
  });
}

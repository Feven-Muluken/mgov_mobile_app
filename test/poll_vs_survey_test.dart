import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgov_apps/features/gov_connect/models/poll_model.dart';
import 'package:mgov_apps/features/gov_connect/models/survey_model.dart';
import 'package:mgov_apps/features/gov_connect/pages/survey_detail_page.dart';
import 'package:mgov_apps/features/gov_connect/pages/surveys_polls_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_login.dart';

SurveyOrPoll aSurvey() => SurveyOrPoll.fromSurvey(Survey.fromJson({
      'id': 3,
      'title': 'Transport survey',
      'description': 'How do you travel?',
      'status': 'active',
      'is_active': true,
      'questions': [
        {'id': 11, 'question_text': 'Main transport?', 'question_type': 'multiple_choice_single', 'options': ['Bus', 'Taxi'], 'is_required': true, 'order': 1},
      ],
    }));

SurveyOrPoll aPoll() => SurveyOrPoll.fromPoll(Poll.fromJson({
      'id': 3, // same id as the survey on purpose
      'question': 'Should the bus lanes be extended?',
      'description': 'Quick poll',
      'options': ['Yes', 'No'],
      'status': 'active',
      'is_active': true,
      'vote_count': 12,
    }));

Future<void> open(WidgetTester tester, SurveyOrPoll item) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: SurveyDetailPage(survey: item)));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(signedIn()));

  group('Poll and Survey look different', () {
    testWidgets('survey', (tester) async {
      await open(tester, aSurvey());
      expect(find.text('Survey'), findsOneWidget); // app bar title
      expect(find.text('SURVEY'), findsOneWidget); // header badge
      expect(find.text('Questions'), findsOneWidget);
      expect(find.text('Submit Survey'), findsOneWidget);
      expect(find.textContaining('Your responses are confidential'), findsOneWidget);
      expect(find.text('Poll'), findsNothing);
      expect(find.text('Cast your vote'), findsNothing);
    });

    testWidgets('poll', (tester) async {
      await open(tester, aPoll());
      expect(find.text('Poll'), findsOneWidget);
      expect(find.text('POLL'), findsOneWidget);
      expect(find.text('Cast your vote'), findsOneWidget);
      expect(find.text('Submit Vote'), findsOneWidget);
      expect(find.textContaining('Your vote is confidential'), findsOneWidget);
      expect(find.text('Survey'), findsNothing);
      expect(find.text('Questions'), findsNothing);
      // the poll question appears once (as the title), not repeated above the options
      expect(find.text('Should the bus lanes be extended?'), findsOneWidget);
    });
  });

  group('bookmark', () {
    testWidgets('saves, shows a filled icon, and removes again', (tester) async {
      await open(tester, aSurvey());
      expect(find.byIcon(Icons.bookmark_border), findsOneWidget);

      await tester.tap(find.byIcon(Icons.bookmark_border));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.bookmark), findsOneWidget);
      expect(find.text('Survey bookmarked'), findsOneWidget);

      final prefs = await SharedPreferences.getInstance();
      expect(jsonDecode(prefs.getString('bookmarked_surveys:user_1')!), ['survey:3']);

      await tester.tap(find.byIcon(Icons.bookmark));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.bookmark_border), findsOneWidget);
      expect(jsonDecode(prefs.getString('bookmarked_surveys:user_1')!), isEmpty);
    });

    testWidgets('a poll and a survey with the same id are saved separately', (tester) async {
      SharedPreferences.setMockInitialValues({
        ...signedIn(),
        'bookmarked_surveys:user_1': jsonEncode(['survey:3']),
      });
      await open(tester, aPoll());
      // the survey:3 bookmark must not mark poll 3 as saved
      expect(find.byIcon(Icons.bookmark_border), findsOneWidget);

      await tester.tap(find.byIcon(Icons.bookmark_border));
      await tester.pumpAndSettle();
      expect(find.text('Poll bookmarked'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(jsonDecode(prefs.getString('bookmarked_surveys:user_1')!), ['survey:3', 'poll:3']);
    });

    testWidgets('an existing bookmark is shown as saved when the page opens', (tester) async {
      SharedPreferences.setMockInitialValues({
        ...signedIn(),
        'bookmarked_surveys:user_1': jsonEncode(['poll:3']),
      });
      await open(tester, aPoll());
      expect(find.byIcon(Icons.bookmark), findsOneWidget);
    });
  });

  group('share', () {
    testWidgets('sends the poll details to the share sheet', (tester) async {
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/share'),
        (call) async {
          calls.add(call);
          return null;
        },
      );
      addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('dev.fluttercommunity.plus/share'), null));

      await open(tester, aPoll());
      await tester.tap(find.byIcon(Icons.share));
      await tester.pumpAndSettle();

      expect(calls, isNotEmpty, reason: 'the share sheet was not opened');
      final args = calls.first.arguments as Map;
      final text = args['text'].toString();
      expect(text, startsWith('POLL'));
      expect(text, contains('Should the bus lanes be extended?'));
      expect(text, contains('• Yes'));
      expect(text, contains('• No'));
      expect(text, contains('12 votes'));
      expect(text, contains('Shared via MyGov Connect App'));
    });
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgov_apps/features/gov_connect/models/survey_model.dart' as model;
import 'package:mgov_apps/features/gov_connect/pages/survey_detail_page.dart';
import 'package:mgov_apps/features/gov_connect/pages/surveys_polls_page.dart';

/// Question types exactly as the backend sends them (apps/feedback/models.py).
Map<String, dynamic> backendSurvey() => {
      'id': 3,
      'title': 'Transport survey',
      'description': 'How do you travel?',
      'status': 'active',
      'is_active': true,
      'response_count': 0,
      'user_has_responded': false,
      'author': null, // the backend allows a missing author
      'created_at': '2025-11-01T10:00:00Z',
      'questions': [
        {'id': 11, 'question_text': 'Main transport?', 'question_type': 'multiple_choice_single', 'options': ['Bus', 'Taxi'], 'is_required': true, 'order': 1},
        {'id': 12, 'question_text': 'Which do you use?', 'question_type': 'multiple_choice_multi', 'options': ['Bus', 'Train'], 'is_required': false, 'order': 2},
        {'id': 13, 'question_text': 'Rate the service', 'question_type': 'rating', 'rating_min': 1, 'rating_max': 3, 'options': [], 'is_required': true, 'order': 3},
        {'id': 14, 'question_text': 'Do you commute daily?', 'question_type': 'yes_no', 'options': [], 'is_required': false, 'order': 4},
        {'id': 15, 'question_text': 'Any comments?', 'question_type': 'text_long', 'options': [], 'is_required': false, 'order': 5},
        {'id': 16, 'question_text': 'Your email', 'question_type': 'email', 'options': [], 'is_required': false, 'order': 6},
        {'id': 17, 'question_text': 'How many trips?', 'question_type': 'number', 'options': [], 'is_required': false, 'order': 7},
        {'id': 18, 'question_text': 'Travel date', 'question_type': 'date', 'options': [], 'is_required': false, 'order': 8},
      ],
    };

void main() {
  test('a survey with no author and extra fields still parses', () {
    final survey = model.Survey.fromJson(backendSurvey());
    expect(survey.title, 'Transport survey');
    expect(survey.questions, hasLength(8));
    expect(survey.questions[2].ratingMax, 3);
    expect(survey.userHasResponded, isFalse);
  });

  testWidgets('every backend question type shows an input', (tester) async {
    tester.view.physicalSize = const Size(1080, 4800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final survey = model.Survey.fromJson(backendSurvey());
    final item = SurveyOrPoll.fromSurvey(survey);
    await tester.pumpWidget(MaterialApp(home: SurveyDetailPage(survey: item)));
    await tester.pumpAndSettle();

    // single choice + yes/no radio buttons: 2 + 2
    expect(find.byType(RadioListTile<String>), findsNWidgets(4));
    // multi select
    expect(find.byType(CheckboxListTile), findsNWidgets(2));
    // rating 1..3
    expect(find.widgetWithText(ChoiceChip, '2'), findsOneWidget);
    // long text, email, number
    expect(find.byType(TextField), findsNWidgets(3));
    // date picker button
    expect(find.text('Choose a date'), findsOneWidget);

    // Every question type renders. (The completion rules are covered in survey_submit_test.dart.)
    expect(find.text('Submit Survey'), findsOneWidget);
  });
}

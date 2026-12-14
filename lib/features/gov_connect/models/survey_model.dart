// Tolerant readers: the backend may send null or a different type; never throw.
List<String> _stringList(dynamic v) =>
    v is List ? v.map((e) => e.toString()).toList() : <String>[];
int _intOf(dynamic v, [int fallback = 0]) => v is int ? v : (int.tryParse('$v') ?? fallback);
String _textOf(dynamic v, [String fallback = '']) => v == null ? fallback : v.toString();
Map<String, dynamic> _mapOf(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

/// Survey Model for Gov Connect App

class Survey {
  final int id;
  final String title;
  final String description;
  final List<String> targetUserTypes;
  final List<String> targetApps;
  final List<String> targetRegions;
  final String? startDate;
  final String? endDate;
  final String status;
  final bool isAnonymous;
  final bool allowMultipleResponses;
  final bool showResultsAfterCompletion;
  final bool publishResultsPublicly;
  final SurveyAuthor author;
  final int responseCount;
  final bool isActive;
  final bool userHasResponded;
  final List<SurveyQuestion> questions;
  final String createdAt;
  final String updatedAt;

  Survey({
    required this.id,
    required this.title,
    required this.description,
    required this.targetUserTypes,
    required this.targetApps,
    required this.targetRegions,
    this.startDate,
    this.endDate,
    required this.status,
    required this.isAnonymous,
    required this.allowMultipleResponses,
    required this.showResultsAfterCompletion,
    required this.publishResultsPublicly,
    required this.author,
    required this.responseCount,
    required this.isActive,
    this.userHasResponded = false,
    required this.questions,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Survey.fromJson(Map<String, dynamic> json) {
    final questions = <SurveyQuestion>[];
    if (json['questions'] is List) {
      for (final q in json['questions']) {
        try {
          questions.add(SurveyQuestion.fromJson(_mapOf(q)));
        } catch (_) {
          // skip one malformed question instead of dropping the whole survey
        }
      }
      questions.sort((a, b) => a.order.compareTo(b.order));
    }
    return Survey(
      id: _intOf(json['id']),
      title: _textOf(json['title'], 'Untitled survey'),
      description: _textOf(json['description']),
      targetUserTypes: _stringList(json['target_user_types']),
      targetApps: _stringList(json['target_apps']),
      targetRegions: _stringList(json['target_regions']),
      startDate: json['start_date']?.toString(),
      endDate: json['end_date']?.toString(),
      status: _textOf(json['status']),
      isAnonymous: json['is_anonymous'] == true,
      allowMultipleResponses: json['allow_multiple_responses'] == true,
      showResultsAfterCompletion: json['show_results_after_completion'] == true,
      publishResultsPublicly: json['publish_results_publicly'] == true,
      author: SurveyAuthor.fromJson(_mapOf(json['author'])),
      responseCount: _intOf(json['response_count']),
      isActive: json['is_active'] == true,
      userHasResponded: json['user_has_responded'] == true,
      questions: questions,
      createdAt: _textOf(json['created_at']),
      updatedAt: _textOf(json['updated_at']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'target_user_types': targetUserTypes,
      'target_apps': targetApps,
      'target_regions': targetRegions,
      'start_date': startDate,
      'end_date': endDate,
      'status': status,
      'is_anonymous': isAnonymous,
      'allow_multiple_responses': allowMultipleResponses,
      'show_results_after_completion': showResultsAfterCompletion,
      'publish_results_publicly': publishResultsPublicly,
      'author': author.toJson(),
      'response_count': responseCount,
      'is_active': isActive,
      'questions': questions.map((q) => q.toJson()).toList(),
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }
}

class SurveyAuthor {
  final int id;
  final String username;
  final String firstName;
  final String lastName;
  final String displayName;

  SurveyAuthor({
    required this.id,
    required this.username,
    required this.firstName,
    required this.lastName,
    required this.displayName,
  });

  factory SurveyAuthor.fromJson(Map<String, dynamic> json) {
    return SurveyAuthor(
      id: _intOf(json['id']),
      username: _textOf(json['username']),
      firstName: _textOf(json['first_name']),
      lastName: _textOf(json['last_name']),
      displayName: _textOf(json['display_name']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'username': username,
      'first_name': firstName,
      'last_name': lastName,
      'display_name': displayName,
    };
  }
}

class SurveyQuestion {
  final int id;
  final String questionText;
  final String questionType;
  final bool isRequired;
  final List<String> options;
  final int order;
  final int ratingMin;
  final int ratingMax;

  SurveyQuestion({
    required this.id,
    required this.questionText,
    required this.questionType,
    required this.isRequired,
    required this.options,
    required this.order,
    this.ratingMin = 1,
    this.ratingMax = 5,
  });

  factory SurveyQuestion.fromJson(Map<String, dynamic> json) {
    return SurveyQuestion(
      id: _intOf(json['id']),
      questionText: _textOf(json['question_text']),
      questionType: _textOf(json['question_type'], 'text'),
      isRequired: json['is_required'] == true,
      options: _stringList(json['options']),
      order: _intOf(json['order']),
      ratingMin: _intOf(json['rating_min'], 1),
      ratingMax: _intOf(json['rating_max'], 5),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'question_text': questionText,
      'question_type': questionType,
      'is_required': isRequired,
      'options': options,
      'order': order,
    };
  }
}



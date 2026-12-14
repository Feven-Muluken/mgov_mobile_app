/// Poll Model for Gov Connect App

// Tolerant readers: the backend may send null or a different type; never throw.
List<String> _stringList(dynamic v) =>
    v is List ? v.map((e) => e.toString()).toList() : <String>[];
int _intOf(dynamic v, [int fallback = 0]) => v is int ? v : (int.tryParse('$v') ?? fallback);
String _textOf(dynamic v, [String fallback = '']) => v == null ? fallback : v.toString();
Map<String, dynamic> _mapOf(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

class Poll {
  final int id;
  final String question;
  final String description;
  final List<String> options;
  final List<String> targetUserTypes;
  final List<String> targetApps;
  final List<String> targetRegions;
  final String status;
  final String? startDate;
  final String? endDate;
  final bool showResultsAfterVote;
  final bool showResultsBeforeVote;
  final Author author;
  final int voteCount;
  final bool isActive;
  final bool userHasVoted;
  final String createdAt;
  final String updatedAt;

  Poll({
    required this.id,
    required this.question,
    required this.description,
    required this.options,
    required this.targetUserTypes,
    required this.targetApps,
    required this.targetRegions,
    required this.status,
    this.startDate,
    this.endDate,
    required this.showResultsAfterVote,
    required this.showResultsBeforeVote,
    required this.author,
    required this.voteCount,
    required this.isActive,
    required this.userHasVoted,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Poll.fromJson(Map<String, dynamic> json) {
    return Poll(
      id: _intOf(json['id']),
      question: _textOf(json['question'], 'Untitled poll'),
      description: _textOf(json['description']),
      options: _stringList(json['options']),
      targetUserTypes: _stringList(json['target_user_types']),
      targetApps: _stringList(json['target_apps']),
      targetRegions: _stringList(json['target_regions']),
      status: _textOf(json['status']),
      startDate: json['start_date']?.toString(),
      endDate: json['end_date']?.toString(),
      showResultsAfterVote: json['show_results_after_vote'] == true,
      showResultsBeforeVote: json['show_results_before_vote'] == true,
      author: Author.fromJson(_mapOf(json['author'])),
      voteCount: _intOf(json['vote_count']),
      isActive: json['is_active'] == true,
      userHasVoted: json['user_has_voted'] == true,
      createdAt: _textOf(json['created_at']),
      updatedAt: _textOf(json['updated_at']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'question': question,
      'description': description,
      'options': options,
      'target_user_types': targetUserTypes,
      'target_apps': targetApps,
      'target_regions': targetRegions,
      'status': status,
      'start_date': startDate,
      'end_date': endDate,
      'show_results_after_vote': showResultsAfterVote,
      'show_results_before_vote': showResultsBeforeVote,
      'author': author.toJson(),
      'vote_count': voteCount,
      'is_active': isActive,
      'user_has_voted': userHasVoted,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }
}

class Author {
  final int id;
  final String username;
  final String firstName;
  final String lastName;
  final String displayName;

  Author({
    required this.id,
    required this.username,
    required this.firstName,
    required this.lastName,
    required this.displayName,
  });

  factory Author.fromJson(Map<String, dynamic> json) {
    return Author(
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



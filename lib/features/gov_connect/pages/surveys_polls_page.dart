import 'package:flutter/material.dart';
import 'package:mgov_apps/core/theme/brand_colors.dart';
import 'package:mgov_apps/features/gov_connect/pages/submit_feedback_page.dart';
import 'package:mgov_apps/features/gov_connect/pages/survey_detail_page.dart';
import 'package:mgov_apps/core/localization/language_provider.dart';
import 'package:mgov_apps/features/gov_connect/models/content_parser.dart';
import 'package:mgov_apps/features/gov_connect/models/poll_model.dart';
import 'package:mgov_apps/features/gov_connect/models/survey_model.dart';
import 'package:mgov_apps/features/gov_connect/core/api_service.dart';
import 'package:mgov_apps/core/utils/local_storage_stub.dart';

// --- Data Model and Enum ---

enum SurveyType { survey, poll }

class SurveyQuestion {
  /// The backend's question id. Answers are saved under this id.
  final int? id;
  final String questionText;
  final List<String> options;
  final String questionType; // backend value, e.g. 'multiple_choice_single', 'text_short', 'rating'
  final bool isRequired;
  final int ratingMin;
  final int ratingMax;

  SurveyQuestion({
    this.id,
    required this.questionText,
    required this.options,
    required this.questionType,
    this.isRequired = true,
    this.ratingMin = 1,
    this.ratingMax = 5,
  });
}

class SurveyOrPoll {
  final SurveyType type;
  final String title;
  final String participantsOrVotes;
  final String daysRemaining;
  final String? category;
  final String? status;
  final String? description;
  final List<SurveyQuestion>? questions;
  final int? id;
  final bool? userHasVoted;

  SurveyOrPoll({
    required this.type,
    required this.title,
    required this.participantsOrVotes,
    required this.daysRemaining,
    this.category,
    this.status,
    this.description,
    this.questions,
    this.id,
    this.userHasVoted,
  });

  /// True when this item belongs under the category chip [chip] (e.g. "Transport", "Health").
  /// Uses the backend's category when there is one; surveys and polls have none yet,
  /// so otherwise the chip word is looked for in the title and description.
  bool matchesCategory(String chip) {
    final wanted = chip.trim().toLowerCase();
    if (wanted.isEmpty) return true;
    if ((category ?? '').trim().toLowerCase() == wanted) return true;
    return '$title ${description ?? ''}'.toLowerCase().contains(wanted);
  }

  /// Stable key for bookmarks, e.g. "survey:3" or "poll:3" (a survey and a poll can share an id).
  String? get bookmarkKey => id == null ? null : '${type.name}:$id';

  // Factory to create from Poll model
  factory SurveyOrPoll.fromPoll(Poll poll) {
    final daysRemaining = _calculateDaysRemaining(poll.endDate);
    return SurveyOrPoll(
      type: SurveyType.poll,
      title: poll.question,
      participantsOrVotes: '${poll.voteCount} votes',
      daysRemaining: daysRemaining,
      status: poll.status,
      description: poll.description,
      id: poll.id,
      userHasVoted: poll.userHasVoted,
      questions: [
        SurveyQuestion(
          questionText: poll.question,
          options: poll.options,
          questionType: 'radio',
        ),
      ],
    );
  }

  // Factory to create from Survey model
  factory SurveyOrPoll.fromSurvey(Survey survey) {
    final daysRemaining = _calculateDaysRemaining(survey.endDate);
    return SurveyOrPoll(
      type: SurveyType.survey,
      title: survey.title,
      participantsOrVotes: '${survey.responseCount} participants',
      daysRemaining: daysRemaining,
      status: survey.status,
      description: survey.description,
      id: survey.id,
      userHasVoted: survey.userHasResponded,
      questions: survey.questions
          .map((q) => SurveyQuestion(
                id: q.id,
                questionText: q.questionText,
                options: q.options,
                questionType: q.questionType,
                isRequired: q.isRequired,
                ratingMin: q.ratingMin,
                ratingMax: q.ratingMax,
              ))
          .toList(),
    );
  }

  static String _calculateDaysRemaining(String? endDate) =>
      formatTimeRemaining(endDate == null ? null : DateTime.tryParse(endDate));
}

/// Turns the surveys and polls API responses into one list. Used by the Surveys & Polls
/// page and by Saved Content. One malformed item never drops the others.
List<SurveyOrPoll> surveyOrPollsFromResponses(ApiResponse surveys, ApiResponse polls) {
  final list = <SurveyOrPoll>[];
  if (surveys.success && surveys.data != null) {
    for (var json in extractList(surveys.data)) {
      try {
        list.add(SurveyOrPoll.fromSurvey(Survey.fromJson(Map<String, dynamic>.from(json))));
      } catch (e) {
        print('Error parsing survey: $e');
      }
    }
  }
  if (polls.success && polls.data != null) {
    for (var json in extractList(polls.data)) {
      try {
        list.add(SurveyOrPoll.fromPoll(Poll.fromJson(Map<String, dynamic>.from(json))));
      } catch (e) {
        print('Error parsing poll: $e');
      }
    }
  }
  return list;
}

// --- The Main Page Widget ---

class SurveysPollsPage extends StatefulWidget {
  const SurveysPollsPage({super.key});

  @override
  State<SurveysPollsPage> createState() => _SurveysPollsPageState();
}

class _SurveysPollsPageState extends State<SurveysPollsPage> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  String _selectedCategory = 'All';
  
  final ApiService _apiService = ApiService();
  List<SurveyOrPoll> _allSurveysPolls = [];
  List<SurveyOrPoll> _filteredSurveysPolls = [];
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    // Initialize TabController for "All" and "My participations"
    _tabController = TabController(length: 2, vsync: this);
    _fetchSurveysAndPolls();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _fetchSurveysAndPolls() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      // Get token from storage
      final token = await getFromLocalStorage('access_token');

      // Fetch both surveys and polls in parallel
      final results = await Future.wait([
        _apiService.getSurveys(token: token),
        _apiService.getPolls(token: token),
      ]);

      final surveysResponse = results[0];
      final pollsResponse = results[1];

      final List<SurveyOrPoll> combinedList = surveyOrPollsFromResponses(surveysResponse, pollsResponse);

      // Both requests failed (no token, expired login, server down...): say so.
      if (!surveysResponse.success && !pollsResponse.success) {
        setState(() {
          _errorMessage = 'Could not load surveys and polls: ${surveysResponse.message}';
          _isLoading = false;
        });
        return;
      }

      setState(() {
        _allSurveysPolls = combinedList;
        _filteredSurveysPolls = combinedList;
        _isLoading = false;
      });

      _applyFilters();
    } catch (e) {
      setState(() {
        _errorMessage = 'Failed to load surveys and polls: $e';
        _isLoading = false;
      });
    }
  }

  void _applyFilters() {
    setState(() {
      if (_selectedCategory == 'All') {
        _filteredSurveysPolls = _allSurveysPolls;
      } else if (_selectedCategory == 'Surveys') {
        _filteredSurveysPolls = _allSurveysPolls
            .where((item) => item.type == SurveyType.survey)
            .toList();
      } else if (_selectedCategory == 'Polls') {
        _filteredSurveysPolls = _allSurveysPolls
            .where((item) => item.type == SurveyType.poll)
            .toList();
      } else {
        // Filter by category (Transport, Health, etc.)
        _filteredSurveysPolls = _allSurveysPolls
            .where((item) => item.matchesCategory(_selectedCategory))
            .toList();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: _buildAppBar(context),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Category Chips Row
          _buildCategoryChips(),
          
          // TabBar (All | My participations)
          _buildTabBar(),
          
          // Alerts Title and Count
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  context.strings.surveysPolls,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  '${_filteredSurveysPolls.length} ${context.strings.results}',
                  style: TextStyle(
                    fontSize: 14,
                    color: BrandColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),

          // Surveys/Polls List View (Tab Content)
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _errorMessage != null
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              _errorMessage!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.red),
                            ),
                            const SizedBox(height: 16),
                            ElevatedButton(
                              onPressed: _fetchSurveysAndPolls,
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                      )
                    : TabBarView(
                        controller: _tabController,
                        children: [
                          // Tab 1: All Surveys & Polls
                          _buildSurveyListView(_filteredSurveysPolls),
                          
                          // Tab 2: My Participations
                          _buildMyParticipations(),
                        ],
                      ),
          ),
        ],
      ),
      
    );
  }

  // --- AppBar Widget ---
  PreferredSizeWidget _buildAppBar(BuildContext context) {
    return AppBar(
      automaticallyImplyLeading: false,
      title: Row(
        children: [
          // IconButton(
          //   icon: const Icon(Icons.arrow_back),
          //   onPressed: () {},
          // ),
          Expanded(
            child: Container(
              height: 40,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
              ),
              // child: TextField(
              //   decoration: InputDecoration(
              //     hintText: context.strings.searchForSurveyPoll,
              //     border: InputBorder.none,
              //     prefixIcon: const Icon(Icons.search, color: Colors.grey),
              //     contentPadding: const EdgeInsets.symmetric(vertical: 8),
              //   ),
              // ),
              child: Text(
                "Survey and Poll Submission"
              ),
            ),
          ),
          // IconButton(
          //   icon: const Icon(Icons.filter_list_rounded),
          //   onPressed: () {},
          // ),
        ],
      ),
      toolbarHeight: 60,
      backgroundColor: Colors.white,
      elevation: 0,
    );
  }

  // --- Category Chips Widget ---
  Widget _buildCategoryChips() {
    final strings = context.strings;
    final categoryData = <Map<String, String>>[
      {'key': 'Surveys', 'label': strings.surveys},
      {'key': 'Polls', 'label': strings.polls},
      {'key': 'All', 'label': strings.all},
      {'key': 'Transport', 'label': strings.transport},
      {'key': 'Health', 'label': strings.health},
      // Any other category the backend sends is added after the fixed chips.
      ...(_allSurveysPolls
              .map((e) => e.category)
              .whereType<String>()
              .map((c) => c.trim())
              .where((c) => c.isNotEmpty)
              .where((c) => !['surveys', 'polls', 'all', 'transport', 'health'].contains(c.toLowerCase()))
              .toSet()
              .toList()
            ..sort())
          .map((c) => {'key': c, 'label': c}),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
      child: Row(
        children: categoryData.map((categoryItem) {
          final categoryKey = categoryItem['key']!;
          final categoryLabel = categoryItem['label']!;
          final isSelected = _selectedCategory == categoryKey;
          
          return Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: ChoiceChip(
              label: Text(
                categoryLabel,
                style: TextStyle(
                  color: isSelected ? Colors.white : Colors.black,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                ),
              ),
              selected: isSelected,
              selectedColor: BrandColors.primary,
              backgroundColor: Colors.grey.shade100,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(
                  color: isSelected ? BrandColors.primary : Colors.grey.shade300,
                ),
              ),
              onSelected: (bool selected) {
                setState(() {
                  _selectedCategory = categoryKey;
                });
                _applyFilters();
              },
            ),
          );
        }).toList(),
      ),
    );
  }

  // --- TabBar Widget ---
  Widget _buildTabBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Container(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: Colors.grey.shade300, width: 1)),
        ),
        child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
        Expanded( 
        child:TabBar(
          controller: _tabController,
          indicatorColor: BrandColors.primary,
          labelColor: Colors.black,
          unselectedLabelColor: Colors.grey.shade600,
          labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500, fontSize: 16),
          tabs: [
            Tab(text: context.strings.all),
            Tab(text: context.strings.myParticipations),
          ],
        ),
        ),

        const SizedBox(width: 8),
        OutlinedButton(
          onPressed: () {
            // TODO: handle feedback action here
            Navigator.push(context, MaterialPageRoute(builder: (context) => SubmitFeedbackPage()));
          },
          style: OutlinedButton.styleFrom(
            side: const BorderSide(color: BrandColors.primary),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          child: const Text('Feedback', style: TextStyle(color: BrandColors.primary),),
        ),
        ]
        ),
      ),
    );
  }
  
  // --- ListView Builder ---
  Widget _buildSurveyListView(List<SurveyOrPoll> data) {
    if (data.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.inbox_outlined, size: 64, color: Colors.grey.shade400),
            const SizedBox(height: 16),
            Text(
              'No surveys or polls available',
              style: TextStyle(fontSize: 16, color: Colors.grey.shade600),
            ),
          ],
        ),
      );
    }
    
    return RefreshIndicator(
      onRefresh: _fetchSurveysAndPolls,
      child: ListView.builder(
        itemCount: data.length,
        padding: EdgeInsets.zero,
        itemBuilder: (context, index) {
          return SurveyPollCard(
            item: data[index],
            onRefresh: _fetchSurveysAndPolls,
          );
        },
      ),
    );
  }

  Widget _buildMyParticipations() {
    final myParticipations = _filteredSurveysPolls
        .where((item) => item.userHasVoted == true)
        .toList();

    if (myParticipations.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.how_to_vote_outlined, size: 64, color: Colors.grey.shade400),
            const SizedBox(height: 16),
            Text(
              context.strings.noActiveParticipations,
              style: TextStyle(fontSize: 16, color: Colors.grey.shade600),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _fetchSurveysAndPolls,
      child: ListView.builder(
        itemCount: myParticipations.length,
        padding: EdgeInsets.zero,
        itemBuilder: (context, index) {
          return SurveyPollCard(
            item: myParticipations[index],
            onRefresh: _fetchSurveysAndPolls,
          );
        },
      ),
    );
  }
}

// --- Survey/Poll Card Widget (Reusable Component) ---

class SurveyPollCard extends StatefulWidget {
  final SurveyOrPoll item;
  final VoidCallback? onRefresh;
  
  const SurveyPollCard({required this.item, this.onRefresh, super.key});

  @override
  State<SurveyPollCard> createState() => _SurveyPollCardState();
}

class _SurveyPollCardState extends State<SurveyPollCard> {
  Color get _cardColor {
    return widget.item.type == SurveyType.survey
        ? Colors.lightGreen.shade50
        : Colors.purple.shade50;
  }

  Color get _iconColor {
    return widget.item.type == SurveyType.survey
        ? Colors.lightGreen.shade700
        : Colors.purple.shade700;
  }

  IconData get _iconData {
    return widget.item.type == SurveyType.survey
        ? Icons.assignment_outlined
        : Icons.bar_chart_rounded;
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
    onTap: () async {
      final result = await Navigator.push(
        context, 
        MaterialPageRoute(builder: (context) => SurveyDetailPage(survey: widget.item))
      );
      // Refresh if submission was successful
      if (result == true && widget.onRefresh != null) {
        widget.onRefresh!();
      }
    },  
    child:Container(
      margin: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 16.0),
      padding: const EdgeInsets.all(16.0),
      decoration: BoxDecoration(
        //color: Colors.white,
        color: Colors.grey.shade200,
        borderRadius: BorderRadius.circular(12.0),
        // boxShadow: [
        //   BoxShadow(
        //     color: Colors.grey.shade200,
        //     blurRadius: 4,
        //     offset: const Offset(0, 2),
        //   ),
        // ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12)
          ),  
          
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,  
          children: [
            Container(
            padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
            decoration: BoxDecoration(
              color: _cardColor,
              borderRadius: BorderRadius.circular(6.0),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(_iconData, size: 16, color: _iconColor),
                const SizedBox(width: 4),
                Text(
                  widget.item.type.name.capitalize(),
                  style: TextStyle(
                    color: _iconColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          
          // Title
          Text(
            widget.item.title,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 10),
              // Participants/Votes
          Row(
            children: [
              const Icon(Icons.people_alt_outlined, size: 14, color: Colors.grey),
              const SizedBox(width: 4),
              Text(widget.item.participantsOrVotes, style: const TextStyle(fontSize: 12, color: Colors.grey)),
            ],
          ),

          const SizedBox(height: 10),

            ]
           )  
          ),  
           
          const SizedBox(height: 5),

          // Remaining Days Row
           Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
          Row(
            children: [
              const Icon(Icons.calendar_today_outlined, size: 14, color: Colors.grey),
              const SizedBox(width: 4),
              Text(widget.item.daysRemaining, style: const TextStyle(fontSize: 12, color: Colors.grey)),
            ],
          ),

          // Category Tag (Right side)
              if (widget.item.category != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: BrandColors.light,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    widget.item.category!,
                    style: TextStyle(
                      fontSize: 12,
                      color: BrandColors.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
          ],
          ),
        ],
      ),
    ),
    );
  }
}

// Extension to capitalize the first letter of the enum name
extension StringExtension on String {
  String capitalize() {
    return "${this[0].toUpperCase()}${substring(1)}";
  }
}
import 'package:flutter/material.dart';
import 'package:mgov_apps/core/theme/brand_colors.dart';
import 'package:share_plus/share_plus.dart';
import 'package:mgov_apps/features/gov_connect/pages/surveys_polls_page.dart';
import 'package:mgov_apps/features/gov_connect/core/api_errors.dart';
import 'package:mgov_apps/features/gov_connect/core/api_service.dart';
import 'package:mgov_apps/core/auth/user_session.dart';

enum _QuestionKind { single, yesNo, rating, multi, text, longText, email, number, date }

// --- The Survey Detail Page Widget ---

class SurveyDetailPage extends StatefulWidget {
  final SurveyOrPoll survey;

  /// Only for tests: lets a fake API stand in for the real server.
  final ApiService? api;

  const SurveyDetailPage({required this.survey, this.api, super.key});

  @override
  State<SurveyDetailPage> createState() => _SurveyDetailPageState();
}

class _SurveyDetailPageState extends State<SurveyDetailPage> {
  // Map to store selected answers for radio questions: {questionIndex: selectedOption}
  final Map<int, String> _selectedAnswers = {};
  // Map to store text answers: {questionIndex: textController}
  final Map<int, TextEditingController> _textControllers = {};
  // Multi-select answers: {questionIndex: selected options}
  final Map<int, Set<String>> _multiAnswers = {};
  
  late final ApiService _apiService = widget.api ?? ApiService();
  bool _isSubmitting = false;
  bool _isBookmarked = false;
  bool _canBookmark = false;
  bool _justSubmitted = false;
  /// Set when the server tells us this survey/poll is closed.
  Failure? _serverBlock;

  bool get _isPoll => widget.survey.type == SurveyType.poll;
  String get _kindName => _isPoll ? 'Poll' : 'Survey';

  @override
  void initState() {
    super.initState();
    _loadBookmarkState();
    // Initialize text controllers for text questions
    final questions = widget.survey.questions ?? [];
    for (int i = 0; i < questions.length; i++) {
      if (_isTextKind(_kindOf(questions[i]))) {
        // Rebuild on typing so the Submit button enables as soon as the answer is valid.
        _textControllers[i] = TextEditingController()..addListener(() => setState(() {}));
      }
    }
  }

  @override
  void dispose() {
    // Dispose all text controllers
    _textControllers.forEach((key, controller) => controller.dispose());
    super.dispose();
  }

  // --- Can this be answered? ------------------------------------------------

  /// Why the user cannot submit right now, or null when they can.
  String? get _blockedReason {
    if (_justSubmitted) return 'Thank you! Your ${_kindName.toLowerCase()} was submitted.';
    if (_serverBlock != null) return _serverBlock!.message;
    final item = widget.survey;
    final status = (item.status ?? '').toLowerCase();
    if (item.daysRemaining == 'Expired' || (status.isNotEmpty && status != 'active')) {
      return 'This ${_kindName.toLowerCase()} is closed.';
    }
    final questions = item.questions ?? [];
    if (questions.isEmpty) {
      return _isPoll ? 'This poll has no options yet.' : 'This survey has no questions yet.';
    }
    return null;
  }

  String get _blockedButtonLabel => _justSubmitted ? 'Submitted' : 'Not available';

  /// How many questions have a valid answer. Every question must be answered to submit.
  int get _answeredCount {
    final questions = widget.survey.questions ?? [];
    var count = 0;
    for (int i = 0; i < questions.length; i++) {
      if (_isValid(i, questions[i])) count++;
    }
    return count;
  }

  bool get _isComplete {
    final total = (widget.survey.questions ?? []).length;
    return total > 0 && _answeredCount == total;
  }

  bool get _canSubmit => _blockedReason == null && _isComplete && !_isSubmitting;

  // --- Bookmark -------------------------------------------------------------
  Future<void> _loadBookmarkState() async {
    final key = widget.survey.bookmarkKey;
    final loggedIn = await UserSession.isLoggedIn();
    final saved = await UserBookmarks.read(UserBookmarks.surveys);
    if (!mounted) return;
    setState(() {
      _canBookmark = loggedIn && key != null; // false for guests
      _isBookmarked = saved.contains(key);
    });
  }

  Future<void> _toggleBookmark() async {
    final key = widget.survey.bookmarkKey;
    if (key == null) return;
    try {
      final nowSaved = await UserBookmarks.toggle(UserBookmarks.surveys, key);
      if (!mounted) return;
      setState(() {
        _canBookmark = nowSaved != null;
        _isBookmarked = nowSaved ?? false;
      });
      if (nowSaved == null) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(nowSaved ? '$_kindName bookmarked' : 'Bookmark removed'),
          duration: const Duration(seconds: 2),
          backgroundColor: nowSaved ? Colors.green : Colors.grey,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to update bookmark: $e'), backgroundColor: Colors.red),
      );
    }
  }

  // --- Share ----------------------------------------------------------------
  Future<void> _share() async {
    final item = widget.survey;
    final text = StringBuffer()
      ..writeln(_isPoll ? 'POLL' : 'SURVEY')
      ..writeln()
      ..writeln(item.title);
    if ((item.description ?? '').trim().isNotEmpty) {
      text
        ..writeln()
        ..writeln(item.description!.trim());
    }
    if (_isPoll) {
      final options = item.questions?.isNotEmpty == true ? item.questions!.first.options : <String>[];
      if (options.isNotEmpty) {
        text
          ..writeln()
          ..writeln('Options:');
        for (final option in options) {
          text.writeln('• $option');
        }
      }
    }
    text
      ..writeln()
      ..writeln('${item.daysRemaining} · ${item.participantsOrVotes}')
      ..writeln()
      ..writeln('Shared via MyGov Connect App');
    try {
      await Share.share(text.toString(), subject: '$_kindName: ${item.title}');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to share: $e'), backgroundColor: Colors.red),
      );
    }
  }

  // Helper to determine the color scheme based on the survey type (e.g., green for surveys)
  Color get _surveyColor {
    return widget.survey.type == SurveyType.survey
        ? Colors.lightGreen.shade700
        : Colors.purple.shade700;
  }

  Color get _surveyBackgroundColor {
    return widget.survey.type == SurveyType.survey
        ? Colors.lightGreen.shade50
        : Colors.purple.shade50;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: _buildAppBar(context),
      body: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 90), // Make space for the fixed bottom button
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Survey Header Section
                _buildHeaderSection(context),

                // Already answered / closed / submitted
                _buildStatusBanner(),

                // Confidentiality Alert
                _buildConfidentialityAlert(),

                // Description
                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Description',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        widget.survey.description!,
                        style: TextStyle(
                          fontSize: 15,
                          height: 1.5,
                          color: Colors.grey.shade800,
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Questions Section
                      Text(
                        _isPoll ? 'Cast your vote' : 'Questions',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 12),
                      // Build each question dynamically
                      ..._buildQuestionWidgets(),
                    ],
                  ),
                ),
                const SizedBox(height: 20), // Extra space at bottom
              ],
            ),
          ),
          // Fixed Bottom Button
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _buildSubmitButton(),
          ),
        ],
      ),
    );
  }

  // --- AppBar Widget ---
  AppBar _buildAppBar(BuildContext context) {
    return AppBar(
      backgroundColor: Colors.white,
      elevation: 0,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back, color: Colors.black),
        onPressed: () => Navigator.of(context).pop(),
      ),
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_isPoll ? Icons.bar_chart_rounded : Icons.assignment_outlined, color: _surveyColor, size: 22),
          const SizedBox(width: 8),
          Text(_kindName, style: TextStyle(color: _surveyColor, fontWeight: FontWeight.bold)),
        ],
      ),
      centerTitle: false,
      actions: [
        if (_canBookmark)
          IconButton(
            tooltip: _isBookmarked ? 'Remove bookmark' : 'Save $_kindName',
            icon: Icon(
              _isBookmarked ? Icons.bookmark : Icons.bookmark_border,
              color: _isBookmarked ? BrandColors.primary : Colors.grey, // same as the News page
            ),
            onPressed: _toggleBookmark,
          ),
        IconButton(
          tooltip: 'Share',
          icon: const Icon(Icons.share, color: Colors.grey),
          onPressed: _share,
        ),
      ],
    );
  }

  // --- Header Section (Title, Dates, Participants, Status) ---
  Widget _buildHeaderSection(BuildContext context) {
    return Container(
      color: _surveyBackgroundColor,
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 20.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Survey Tag
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: _surveyColor,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(_isPoll ? Icons.bar_chart_rounded : Icons.assignment_outlined, color: Colors.white, size: 16),
                const SizedBox(width: 6),
                Text(
                  _kindName.toUpperCase(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                    letterSpacing: 0.8,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // Title
          Text(
            widget.survey.title,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 15),
          // Details Row: Days Remaining & Participants
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.calendar_today_outlined, size: 14, color: Colors.grey),
                      const SizedBox(width: 4),
                      Text(
                        widget.survey.daysRemaining,
                        style: const TextStyle(fontSize: 13, color: Colors.grey),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(Icons.people_alt_outlined, size: 14, color: Colors.grey),
                      const SizedBox(width: 4),
                      Text(
                        widget.survey.participantsOrVotes,
                        style: const TextStyle(fontSize: 13, color: Colors.grey),
                      ),
                    ],
                  ),
                ],
              ),
              // Status Chip
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.green.shade600, // Always green for 'Active'
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  widget.survey.status!,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // --- Status banner (already answered, closed, submitted) ---
  Widget _buildStatusBanner() {
    final reason = _blockedReason;
    if (reason == null) return const SizedBox.shrink();
    final done = _justSubmitted;
    final color = done ? Colors.green : Colors.orange;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.shade50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.shade200),
      ),
      child: Row(
        children: [
          Icon(done ? Icons.check_circle_outline : Icons.info_outline, color: color.shade700),
          const SizedBox(width: 10),
          Expanded(child: Text(reason, style: TextStyle(color: color.shade900, fontSize: 14))),
        ],
      ),
    );
  }

  // --- Confidentiality Alert Widget ---
  Widget _buildConfidentialityAlert() {
    return Container(
      margin: const EdgeInsets.all(16.0),
      padding: const EdgeInsets.all(12.0),
      decoration: BoxDecoration(
        color: BrandColors.light,
        borderRadius: BorderRadius.circular(8.0),
        border: Border.all(color: BrandColors.border),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, color: BrandColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _isPoll ? 'Your vote is confidential and anonymous.' : 'Your responses are confidential and anonymous.',
              style: TextStyle(color: BrandColors.primary, fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }

  // --- Question types -------------------------------------------------------
  //
  // The backend sends: multiple_choice_single, multiple_choice_multi, text_short,
  // text_long, rating, yes_no, email, number, date. Older or unknown names are
  // handled too: anything with options becomes a single choice, anything else text.

  bool _isTextKind(_QuestionKind k) =>
      k == _QuestionKind.text ||
      k == _QuestionKind.longText ||
      k == _QuestionKind.email ||
      k == _QuestionKind.number;

  _QuestionKind _kindOf(SurveyQuestion q) {
    final t = q.questionType.toLowerCase();
    if (t == 'multiple_choice_multi' || t.contains('checkbox') || t.contains('multi_select')) {
      return _QuestionKind.multi;
    }
    if (t == 'yes_no' || t == 'boolean') return _QuestionKind.yesNo;
    if (t == 'rating') return _QuestionKind.rating;
    if (t == 'text_long' || t == 'textarea') return _QuestionKind.longText;
    if (t == 'email') return _QuestionKind.email;
    if (t == 'number') return _QuestionKind.number;
    if (t == 'date') return _QuestionKind.date;
    if (t == 'multiple_choice_single' || t == 'radio' || t == 'radio_scale' || t == 'dropdown') {
      return _QuestionKind.single;
    }
    if (t == 'text_short' || t == 'text') return _QuestionKind.text;
    return q.options.isNotEmpty ? _QuestionKind.single : _QuestionKind.text;
  }

  List<String> _optionsFor(SurveyQuestion q, _QuestionKind kind) {
    if (kind == _QuestionKind.yesNo && q.options.isEmpty) return const ['Yes', 'No'];
    if (kind == _QuestionKind.rating) {
      final min = q.ratingMin;
      final max = q.ratingMax < q.ratingMin ? q.ratingMin : q.ratingMax;
      return [for (int v = min; v <= max; v++) '$v'];
    }
    return q.options;
  }

  // --- Dynamic Question Widgets Builder ---
  List<Widget> _buildQuestionWidgets() {
    final questions = widget.survey.questions ?? [];
    if (questions.isEmpty) {
      return [
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: Text('This survey has no questions yet.', style: TextStyle(color: Colors.grey)),
        ),
      ];
    }
    List<Widget> questionWidgets = [];
    for (int i = 0; i < questions.length; i++) {
      final question = questions[i];
      final kind = _kindOf(question);
      questionWidgets.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // A poll's question is already the page title, so only a survey repeats it per question.
              if (!_isPoll) ...[
                Text(
                  '${i + 1} - ${question.questionText}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 10),
              ],
              _buildInput(i, question, kind),
            ],
          ),
        ),
      );
    }
    return questionWidgets;
  }

  Widget _buildInput(int index, SurveyQuestion question, _QuestionKind kind) {
    switch (kind) {
      case _QuestionKind.single:
      case _QuestionKind.yesNo:
        return _buildRadioOptions(index, _optionsFor(question, kind));
      case _QuestionKind.rating:
        return _buildRating(index, _optionsFor(question, kind));
      case _QuestionKind.multi:
        return _buildCheckboxes(index, question.options);
      case _QuestionKind.date:
        return _buildDatePicker(index);
      case _QuestionKind.text:
      case _QuestionKind.longText:
      case _QuestionKind.email:
      case _QuestionKind.number:
        return _buildTextInput(index, kind);
    }
  }

  // --- Single choice / Yes-No ---
  Widget _buildRadioOptions(int questionIndex, List<String> options) {
    if (options.isEmpty) {
      return const Text('No options available for this question.', style: TextStyle(color: Colors.grey));
    }
    return Column(
      children: options.map((option) {
        return RadioListTile<String>(
          title: Text(option),
          value: option,
          groupValue: _selectedAnswers[questionIndex],
          onChanged: (String? value) {
            setState(() {
              _selectedAnswers[questionIndex] = value!;
            });
          },
          dense: true,
          contentPadding: EdgeInsets.zero,
        );
      }).toList(),
    );
  }

  // --- Rating scale ---
  Widget _buildRating(int questionIndex, List<String> values) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: values.map((v) {
        final selected = _selectedAnswers[questionIndex] == v;
        return ChoiceChip(
          label: Text(v),
          selected: selected,
          selectedColor: BrandColors.primary,
          labelStyle: TextStyle(color: selected ? Colors.white : Colors.black),
          onSelected: (_) => setState(() => _selectedAnswers[questionIndex] = v),
        );
      }).toList(),
    );
  }

  // --- Multiple select ---
  Widget _buildCheckboxes(int questionIndex, List<String> options) {
    if (options.isEmpty) {
      return const Text('No options available for this question.', style: TextStyle(color: Colors.grey));
    }
    final selected = _multiAnswers.putIfAbsent(questionIndex, () => <String>{});
    return Column(
      children: options.map((option) {
        return CheckboxListTile(
          title: Text(option),
          value: selected.contains(option),
          onChanged: (checked) {
            setState(() {
              if (checked == true) {
                selected.add(option);
              } else {
                selected.remove(option);
              }
            });
          },
          dense: true,
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
        );
      }).toList(),
    );
  }

  // --- Date ---
  Widget _buildDatePicker(int questionIndex) {
    final value = _selectedAnswers[questionIndex];
    return OutlinedButton.icon(
      icon: const Icon(Icons.calendar_today_outlined, size: 18),
      label: Text(value ?? 'Choose a date'),
      onPressed: () async {
        final now = DateTime.now();
        final picked = await showDatePicker(
          context: context,
          initialDate: now,
          firstDate: DateTime(1900),
          lastDate: DateTime(now.year + 20),
        );
        if (picked != null) {
          final m = picked.month.toString().padLeft(2, '0');
          final d = picked.day.toString().padLeft(2, '0');
          setState(() => _selectedAnswers[questionIndex] = '${picked.year}-$m-$d');
        }
      },
    );
  }

  // --- Text / email / number ---
  Widget _buildTextInput(int questionIndex, _QuestionKind kind) {
    return TextField(
      controller: _textControllers[questionIndex],
      maxLines: kind == _QuestionKind.longText ? 4 : 1,
      keyboardType: kind == _QuestionKind.email
          ? TextInputType.emailAddress
          : kind == _QuestionKind.number
              ? const TextInputType.numberWithOptions(decimal: true, signed: true)
              : (kind == _QuestionKind.longText ? TextInputType.multiline : TextInputType.text),
      decoration: InputDecoration(
        hintText: kind == _QuestionKind.email
            ? 'name@example.com'
            : kind == _QuestionKind.number
                ? 'Enter a number'
                : 'Type your answer here...',
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: BrandColors.primary, width: 2),
        ),
        fillColor: Colors.grey.shade100,
        filled: true,
      ),
    );
  }

  /// The current answer to question [i], or null if it is not answered.
  dynamic _answerFor(int i, SurveyQuestion q) {
    switch (_kindOf(q)) {
      case _QuestionKind.single:
      case _QuestionKind.yesNo:
      case _QuestionKind.date:
        return _selectedAnswers[i];
      case _QuestionKind.rating:
        final v = _selectedAnswers[i];
        return v == null ? null : int.tryParse(v) ?? v;
      case _QuestionKind.multi:
        final set = _multiAnswers[i];
        return (set == null || set.isEmpty) ? null : set.toList();
      case _QuestionKind.number:
        final t = _textControllers[i]?.text.trim() ?? '';
        if (t.isEmpty) return null;
        return num.tryParse(t) ?? t;
      case _QuestionKind.email:
      case _QuestionKind.text:
      case _QuestionKind.longText:
        final t = _textControllers[i]?.text.trim() ?? '';
        return t.isEmpty ? null : t;
    }
  }

  bool _isValid(int i, SurveyQuestion q) {
    final answer = _answerFor(i, q);
    if (answer == null) return false; // complete means every question is answered
    if (_kindOf(q) == _QuestionKind.email) {
      return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(answer.toString());
    }
    if (_kindOf(q) == _QuestionKind.number) return answer is num;
    return true;
  }

  // --- Submit Survey or Poll ---
  void _showError(String message, {bool retry = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        duration: const Duration(seconds: 5),
        action: retry ? SnackBarAction(label: 'Retry', textColor: Colors.white, onPressed: _handleSubmission) : null,
      ),
    );
  }

  Future<void> _handleSubmission() async {
    if (_isSubmitting || !_canSubmit) return;

    setState(() => _isSubmitting = true);
    final what = _kindName.toLowerCase();

    try {
      final token = await UserSession.accessToken();
      if (token == null) {
        if (!mounted) return;
        setState(() => _isSubmitting = false);
        _showError('Please log in to take part in this $what.');
        return;
      }

      final ApiResponse response =
          _isPoll ? await _submitPollVote(token) : await _submitSurveyResponse(token);
      if (!mounted) return;

      if (response.success) {
        final data = response.data;
        final message = (data is Map ? data['message'] : null)?.toString() ??
            (_isPoll ? 'Vote submitted successfully!' : 'Survey submitted successfully!');
        setState(() {
          _isSubmitting = false;
          _justSubmitted = true;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message), backgroundColor: Colors.green),
        );
        await Future.delayed(const Duration(seconds: 1));
        if (mounted) Navigator.pop(context, true); // true = the list should refresh
        return;
      }

      final failure = describeFailure(response, what: what);
      setState(() {
        _isSubmitting = false;
        // Only a closed survey locks the page. "Already submitted" just shows the message,
        // and the page stays usable as before.
        if (failure.kind == FailureKind.closed) {
          _serverBlock = failure;
        }
      });
      _showError(failure.message, retry: failure.canRetry);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      _showError(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<ApiResponse> _submitPollVote(String token) async {
    // Get selected option index
    final selectedAnswer = _selectedAnswers[0]; // Polls have only one question
    if (selectedAnswer == null) {
      throw Exception('Please select an option');
    }

    // Find the index of the selected option
    final optionIndex = widget.survey.questions![0].options.indexOf(selectedAnswer);
    
    if (optionIndex == -1) {
      throw Exception('Invalid option selected');
    }
    
    return await _apiService.votePoll(
      pollId: widget.survey.id!,
      selectedOption: optionIndex,
      appName: 'my_gov_connect',
      token: token,
    );
  }

  Future<ApiResponse> _submitSurveyResponse(String token) async {
    // Answers are saved under the backend's question id.
    final Map<String, dynamic> responses = {};
    final questions = widget.survey.questions ?? [];

    for (int i = 0; i < questions.length; i++) {
      final answer = _answerFor(i, questions[i]);
      if (answer == null) continue; // optional question left blank
      responses['${questions[i].id ?? i + 1}'] = answer;
    }

    return await _apiService.submitSurveyResponse(
      surveyId: widget.survey.id!,
      responses: responses,
      appName: 'my_gov_connect',
      isComplete: true,
      token: token,
    );
  }

  // --- Submit Button ---
  Widget _buildSubmitButton() {
    final total = (widget.survey.questions ?? []).length;
    final blocked = _blockedReason != null;

    // A short line that says why the button is off, or how far along the user is.
    String? hint;
    if (!blocked && !_isComplete) {
      hint = _isPoll
          ? 'Select an option to vote.'
          : 'Answer all questions to submit ($_answeredCount of $total answered).';
    }

    return Container(
      padding: const EdgeInsets.all(16.0),
      decoration: const BoxDecoration(
        color: Colors.white,
        boxShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 6, offset: Offset(0, -2))],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hint != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(hint, style: TextStyle(fontSize: 13, color: Colors.grey.shade700)),
            ),
          ElevatedButton(
            onPressed: _canSubmit ? _handleSubmission : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: BrandColors.primary,
              foregroundColor: Colors.white,
              disabledBackgroundColor: Colors.grey.shade300,
              disabledForegroundColor: Colors.grey.shade600,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              minimumSize: const Size(double.infinity, 50),
            ),
            child: _isSubmitting
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        blocked ? _blockedButtonLabel : (_isPoll ? 'Submit Vote' : 'Submit Survey'),
                        style: const TextStyle(fontSize: 16),
                      ),
                      if (!blocked) ...[
                        const SizedBox(width: 2),
                        const Icon(Icons.arrow_forward, size: 18),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

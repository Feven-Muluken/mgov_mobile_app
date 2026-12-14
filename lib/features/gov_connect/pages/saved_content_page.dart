import 'package:flutter/material.dart';
import 'package:mgov_apps/core/theme/brand_colors.dart';
import 'package:mgov_apps/core/auth/user_session.dart';
import 'package:mgov_apps/features/gov_connect/core/api_service.dart';
import 'package:mgov_apps/features/gov_connect/models/content_parser.dart';
import 'package:mgov_apps/features/gov_connect/pages/alert_detail_page.dart';
import 'package:mgov_apps/features/gov_connect/pages/alert_page.dart' as alert_page;
import 'package:mgov_apps/features/gov_connect/pages/news_detail_page.dart';
import 'package:mgov_apps/features/gov_connect/pages/news_page.dart' as news_page;
import 'package:mgov_apps/features/gov_connect/pages/surveys_polls_page.dart';

class SavedContentPage extends StatefulWidget {
  const SavedContentPage({super.key});

  @override
  State<SavedContentPage> createState() => _SavedContentPageState();
}

class _SavedContentPageState extends State<SavedContentPage> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final ApiService _apiService = ApiService();
  
  // Bookmarked titles
  List<String> _bookmarkedAlerts = [];
  List<String> _bookmarkedNews = [];
  List<String> _bookmarkedSurveys = []; // keys like "survey:3" / "poll:3"
  
  // Filtered items
  List<alert_page.Alert> _savedAlerts = [];
  List<news_page.NewsArticle> _savedNews = [];
  List<SurveyOrPoll> _savedSurveys = [];
  
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadSavedContent();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadSavedContent() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      // Only the signed-in user's own bookmarks
      if (!await UserSession.isLoggedIn()) {
        if (!mounted) return;
        setState(() {
          _isLoading = false;
          _savedAlerts = [];
          _savedNews = [];
          _savedSurveys = [];
          _errorMessage = 'Please log in to see your saved content.';
        });
        return;
      }
      _bookmarkedAlerts = await UserBookmarks.read(UserBookmarks.alerts);
      _bookmarkedNews = await UserBookmarks.read(UserBookmarks.news);
      _bookmarkedSurveys = await UserBookmarks.read(UserBookmarks.surveys);

      // Fetch all alerts and news
      await Future.wait([
        _fetchAndFilterAlerts(),
        _fetchAndFilterNews(),
        _fetchAndFilterSurveys(),
      ]);

      setState(() {
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
        _errorMessage = 'Failed to load saved content: $e';
      });
    }
  }

  Future<void> _fetchAndFilterAlerts() async {
    try {
      final response = await _apiService.getAlerts();
      
      if (response.success && response.data != null) {
        final List<dynamic> alertsData = visibleContent(response.data);
        
        final allAlerts = alertsData.map((json) => _parseAlert(json)).toList();
        
        // Filter to only bookmarked alerts
        setState(() {
          _savedAlerts = allAlerts.where((alert) => 
            _bookmarkedAlerts.contains(alert.title)
          ).toList();
        });
      }
    } catch (e) {
      print('Error fetching alerts: $e');
    }
  }

  Future<void> _fetchAndFilterSurveys() async {
    try {
      if (_bookmarkedSurveys.isEmpty) {
        setState(() => _savedSurveys = []);
        return;
      }
      final token = await UserSession.accessToken();
      final results = await Future.wait([
        _apiService.getSurveys(token: token),
        _apiService.getPolls(token: token),
      ]);
      final all = surveyOrPollsFromResponses(results[0], results[1]);
      setState(() {
        _savedSurveys = all.where((item) => _bookmarkedSurveys.contains(item.bookmarkKey)).toList();
      });
    } catch (e) {
      print('Error fetching surveys: $e');
    }
  }

  Future<void> _fetchAndFilterNews() async {
    try {
      final response = await _apiService.getNews();
      
      if (response.success && response.data != null) {
        final List<dynamic> newsData = visibleContent(response.data);
        
        final allNews = newsData.map((json) => _parseNews(json)).toList();
        
        // Filter to only bookmarked news
        setState(() {
          _savedNews = allNews.where((news) => 
            _bookmarkedNews.contains(news.title)
          ).toList();
        });
      }
    } catch (e) {
      print('Error fetching news: $e');
    }
  }

  alert_page.Alert _parseAlert(dynamic json) => alert_page.alertFromJson(json);

  news_page.NewsArticle _parseNews(dynamic json) => news_page.newsFromJson(json);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text('Saved Content', style: TextStyle(color: Colors.black)),
        centerTitle: false,
        bottom: TabBar(
          controller: _tabController,
          labelColor: BrandColors.primary,
          unselectedLabelColor: Colors.grey,
          indicatorColor: BrandColors.primary,
          tabs: const [
            Tab(text: 'Alerts'),
            Tab(text: 'News'),
            Tab(text: 'Surveys & Polls'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(_errorMessage!, style: const TextStyle(color: Colors.red)),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: _loadSavedContent,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              : TabBarView(
                  controller: _tabController,
                  children: [
                    _buildAlertsTab(),
                    _buildNewsTab(),
                    _buildSurveysTab(),
                  ],
                ),
    );
  }

  Widget _buildAlertsTab() {
    if (_savedAlerts.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.bookmark_border, size: 64, color: Colors.grey.shade400),
            const SizedBox(height: 16),
            Text(
              'No saved alerts',
              style: TextStyle(fontSize: 16, color: Colors.grey.shade600),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadSavedContent,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _savedAlerts.length,
        itemBuilder: (context, index) {
          final alert = _savedAlerts[index];
          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: ListTile(
              leading: Icon(
                Icons.warning_amber_rounded,
                color: alert.type == alert_page.AlertType.emergency
                    ? Colors.red
                    : BrandColors.primary,
              ),
              title: Text(
                alert.title,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(alert.location),
              trailing: const Icon(Icons.arrow_forward_ios, size: 16),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => AlertDetailPage(alert: alert),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }

  Widget _buildSurveysTab() {
    if (_savedSurveys.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.bookmark_border, size: 64, color: Colors.grey.shade400),
            const SizedBox(height: 16),
            Text(
              'No saved surveys or polls',
              style: TextStyle(fontSize: 16, color: Colors.grey.shade600),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadSavedContent,
      child: ListView.builder(
        itemCount: _savedSurveys.length,
        itemBuilder: (context, index) {
          // The same card as the Surveys & Polls tab (Survey and Poll look different).
          return SurveyPollCard(item: _savedSurveys[index], onRefresh: _loadSavedContent);
        },
      ),
    );
  }

  Widget _buildNewsTab() {
    if (_savedNews.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.bookmark_border, size: 64, color: Colors.grey.shade400),
            const SizedBox(height: 16),
            Text(
              'No saved news',
              style: TextStyle(fontSize: 16, color: Colors.grey.shade600),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadSavedContent,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _savedNews.length,
        itemBuilder: (context, index) {
          final news = _savedNews[index];
          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: ListTile(
              leading: news.imageUrls.isNotEmpty
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.network(
                        news.imageUrls.first,
                        width: 60,
                        height: 60,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) {
                          return Container(
                            width: 60,
                            height: 60,
                            color: Colors.grey.shade300,
                            child: const Icon(Icons.image),
                          );
                        },
                      ),
                    )
                  : Container(
                      width: 60,
                      height: 60,
                      color: Colors.grey.shade300,
                      child: const Icon(Icons.article),
                    ),
              title: Text(
                news.title,
                style: const TextStyle(fontWeight: FontWeight.bold),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(news.timeAgo),
              trailing: const Icon(Icons.arrow_forward_ios, size: 16),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => NewsDetailPage(article: news),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}






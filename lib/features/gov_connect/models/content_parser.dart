/// One place that understands the backend's content JSON (news, alerts, ...).
///
/// Every page used to read the JSON on its own and looked for field names the
/// backend does not send (for example `description` instead of `summary`).
/// All pages now go through [ContentJson], which:
///   * accepts the backend's real names first (summary, content_body,
///     featured_images, published_at, category, extra_data),
///   * also accepts older or alternative names,
///   * never throws on missing, null or unexpected values,
///   * never invents data (no placeholder images or fake text).
library;

import 'package:mgov_apps/features/gov_connect/constants/api_constants.dart';
import 'package:timeago/timeago.dart' as timeago;

const List<String> _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// The wording for the `timeago` package: just a count and a unit, with weeks
/// (which its own messages do not have). "ago" and "remaining" are added by
/// the callers.
class _UnitMessages implements timeago.LookupMessages {
  static String _unit(int count, String name) => '$count $name${count == 1 ? '' : 's'}';

  @override
  String lessThanOneMinute(int seconds) => _unit(1, 'minute');
  @override
  String aboutAMinute(int minutes) => _unit(1, 'minute');
  @override
  String minutes(int minutes) => _unit(minutes, 'minute');
  @override
  String aboutAnHour(int minutes) => minutes < 60 ? _unit(minutes, 'minute') : _unit(1, 'hour');
  @override
  String hours(int hours) => hours < 24 ? _unit(hours, 'hour') : _unit(1, 'day');
  @override
  String aDay(int hours) => _unit(1, 'day');
  @override
  String days(int days) => days < 7 ? _unit(days, 'day') : _unit(days ~/ 7, 'week');
  @override
  String aboutAMonth(int days) => _unit(1, 'month');
  @override
  String months(int months) => _unit(months < 12 ? months : 11, 'month');
  @override
  String aboutAYear(int year) => _unit(1, 'year');
  @override
  String years(int years) => _unit(years, 'year');
  @override
  String prefixAgo() => '';
  @override
  String prefixFromNow() => '';
  @override
  String suffixAgo() => '';
  @override
  String suffixFromNow() => '';
  @override
  String wordSeparator() => ' ';
}

const String _unitLocale = 'mgov_units';

/// The time between [from] and a later [to] in one unit, counted by `timeago`:
/// "5 minutes", "3 hours", "1 day", "2 weeks", "4 months" or "1 year".
/// Null when it is less than a minute.
String? formatTimeSpan(DateTime from, DateTime to) {
  if (to.difference(from).inMinutes < 1) return null;
  timeago.setLocaleMessages(_unitLocale, _UnitMessages());
  return timeago.format(from, clock: to, locale: _unitLocale);
}

/// "3 days ago", "2 weeks ago", "Just now" ... or [fallback] when [date] is unknown.
String formatTimeAgo(DateTime? date, {String fallback = '', DateTime? now}) {
  if (date == null) return fallback;
  final span = formatTimeSpan(date, now ?? DateTime.now());
  return span == null ? 'Just now' : '$span ago';
}

/// When something was posted, with the real date: "1 day ago · Nov 25, 2026".
String formatPosted(DateTime? date, {String fallback = '', DateTime? now}) {
  if (date == null) return fallback;
  return '${formatTimeAgo(date, now: now)} · ${formatDate(date.toLocal())}';
}

/// How long until [end]: "5 hours remaining", "2 months remaining", "Expired"
/// or "No deadline".
String formatTimeRemaining(DateTime? end, {DateTime? now}) {
  if (end == null) return 'No deadline';
  final current = now ?? DateTime.now();
  if (!end.isAfter(current)) return 'Expired';
  final span = formatTimeSpan(current, end);
  return span == null ? 'Less than a minute remaining' : '$span remaining';
}

/// "Nov 12, 2025"
String formatDate(DateTime date) => '${_months[date.month - 1]} ${date.day}, ${date.year}';

/// "3:05 PM"
String formatTime(DateTime date) {
  final hour12 = date.hour % 12 == 0 ? 12 : date.hour % 12;
  final minute = date.minute.toString().padLeft(2, '0');
  return '$hour12:$minute ${date.hour >= 12 ? 'PM' : 'AM'}';
}

class ContentJson {
  final Map<String, dynamic> raw;

  ContentJson(dynamic json)
      : raw = json is Map ? Map<String, dynamic>.from(json) : <String, dynamic>{};

  Map<String, dynamic> get _extra =>
      raw['extra_data'] is Map ? Map<String, dynamic>.from(raw['extra_data']) : <String, dynamic>{};

  /// First non-empty value among [keys], looking at the top level, then in `extra_data`.
  dynamic _first(List<String> keys) {
    for (final map in [raw, _extra]) {
      for (final key in keys) {
        final value = map[key];
        if (value == null) continue;
        if (value is String && value.trim().isEmpty) continue;
        if (value is List && value.isEmpty) continue;
        return value;
      }
    }
    return null;
  }

  String _text(List<String> keys, {String fallback = ''}) {
    final value = _first(keys);
    if (value == null) return fallback;
    if (value is Map) {
      return (value['name'] ?? value['title'] ?? fallback).toString();
    }
    return value.toString().trim();
  }

  // ---------------------------------------------------------------- identity

  int? get id => int.tryParse('${raw['id']}');
  String get slug => _text(['slug']);

  // ----------------------------------------------------------------- text

  String get title => _text(['title', 'headline', 'name', 'message'], fallback: 'Untitled');

  /// Short text for lists. Backend field: `summary`.
  String get summary => _text(['summary', 'description', 'snippet', 'excerpt']);

  /// Full text for detail pages. Backend field: `content_body`.
  /// Falls back to the summary so a detail page is never empty when only a summary exists.
  String get body => _text(['content_body', 'body', 'content', 'article_body', 'details'], fallback: summary);

  /// The headline of an article is the backend's summary. Null when it has none.
  String? get headline => summary.isEmpty ? null : summary;

  String get category => _text(['category', 'category_name'], fallback: 'General');

  /// Name the backend gives this kind of content for this app ("News" / "Alert").
  /// Backend field: `content_type_label`.
  String get contentTypeLabel => _text(['content_type_label']);

  String get author => _text(['author', 'author_name']);

  int get viewCount => int.tryParse('${raw['view_count']}') ?? 0;

  // --------------------------------------------------------------- images

  /// Image URLs as a clean list (backend field: `featured_images`). Empty if none.
  List<String> get images {
    final value = _first(['featured_images', 'featured_image', 'images', 'image']);
    final urls = <String>[];
    if (value is List) {
      for (final item in value) {
        if (item is Map) {
          final url = (item['url'] ?? item['file'] ?? item['image'])?.toString();
          if (url != null && url.trim().isNotEmpty) urls.add(url.trim());
        } else if (item != null && item.toString().trim().isNotEmpty) {
          urls.add(item.toString().trim());
        }
      }
    } else if (value is String && value.trim().isNotEmpty) {
      urls.add(value.trim());
    }
    // The backend may send full URLs or relative media paths such as /media/news/a.jpg.
    return urls.map(_absoluteUrl).whereType<String>().toList();
  }

  static String? _absoluteUrl(String url) {
    if (url.startsWith('http://') || url.startsWith('https://')) return url;
    if (url.startsWith('/')) return '${ApiConstants.baseUrl}$url';
    return null; // not a usable image address
  }

  // ---------------------------------------------------------------- dates

  DateTime? get publishedAt {
    final value = _first(['published_at', 'created_at', 'date']);
    if (value == null) return null;
    return DateTime.tryParse(value.toString())?.toLocal();
  }

  /// Relative time followed by the real date.
  String get timeAgo => formatPosted(publishedAt, fallback: 'Recently');

  /// "Nov 12, 2025" or null when the backend has no date.
  String? get dateLabel => publishedAt == null ? null : formatDate(publishedAt!);

  /// "3:05 PM" or null when the backend has no date.
  String? get timeLabel => publishedAt == null ? null : formatTime(publishedAt!);

  // --------------------------------------------------------------- alerts

  /// One of: `emergency`, `weather`, `service`.
  ///
  /// The backend stores every alert with content_type `emergency` and puts the real
  /// kind in `category` (EMERGENCY / WEATHER / SERVICE), so `category` is checked
  /// before `content_type`.
  String get alertType {
    String? normalize(dynamic v) {
      final s = v?.toString().toLowerCase() ?? '';
      if (s.contains('emerg')) return 'emergency';
      if (s.contains('weather')) return 'weather';
      if (s.contains('service')) return 'service';
      return null;
    }

    for (final key in ['alert_type', 'type']) {
      final found = normalize(raw[key]) ?? normalize(_extra[key]);
      if (found != null) return found;
    }
    final fromCategory = normalize(_text(['category']));
    if (fromCategory != null) return fromCategory;
    return normalize(raw['content_type']) ?? 'service';
  }

  /// Place the alert applies to. Empty if the backend has none.
  String get location {
    final direct = _text(['location', 'region', 'address', 'city']);
    if (direct.isNotEmpty) return direct;
    final regions = _first(['target_regions', 'target_cities']);
    if (regions is List) return regions.map((e) => e.toString()).join(', ');
    return '';
  }

  List<String> get evacuationCenters {
    final value = _first(['evacuation_centers', 'shelters']);
    if (value is! List) return const [];
    return value
        .map((e) => e is Map ? (e['name'] ?? e['title'] ?? '').toString() : e.toString())
        .where((s) => s.trim().isNotEmpty)
        .toList();
  }

  /// "Active" unless the backend says otherwise or the alert has expired.
  String get status {
    final explicit = _text(['alert_status', 'state']);
    if (explicit.isNotEmpty) return explicit;
    final expires = DateTime.tryParse('${raw['expires_at']}');
    if (expires != null && expires.isBefore(DateTime.now())) return 'Expired';
    return 'Active';
  }
}

/// How far the phone's clock may lag behind the server before a just-published
/// item would be mistaken for a scheduled one.
const Duration _clockTolerance = Duration(minutes: 5);

/// The news or alerts a reader should see: already published and not expired.
/// An item without a date is shown. Expiry only works once the server sends
/// `expires_at`.
List<dynamic> visibleContent(dynamic data, {DateTime? now}) {
  final current = now ?? DateTime.now();
  return extractList(data).where((item) {
    if (item is! Map) return true;
    final published = DateTime.tryParse('${item['published_at']}');
    if (published != null && published.isAfter(current.add(_clockTolerance))) return false;
    final expires = DateTime.tryParse('${item['expires_at']}');
    return expires == null || expires.isAfter(current);
  }).toList();
}

/// Reads a list response in any common shape: `[...]`, `{results: [...]}`,
/// `{data: [...]}` or `{items: [...]}`.
List<dynamic> extractList(dynamic data) {
  if (data is List) return data;
  if (data is Map) {
    for (final key in ['results', 'data', 'items']) {
      final value = data[key];
      if (value is List) return value;
    }
  }
  return const [];
}

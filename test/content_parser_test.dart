import 'package:flutter_test/flutter_test.dart';
import 'package:mgov_apps/features/gov_connect/models/content_parser.dart';

// Payloads copied from the live backend (/api/my-gov-connect/news/ and /alerts/).
const newsWithNullDate = {
  "id": 9,
  "title": "President Recip Tayb Erdogan Visits Ethiopia.",
  "slug": "president-recip-tayb-erdogan-visits-ethiopia",
  "summary": "Article: Prime Minister Dr. Abiy Ahmed and President Erdogan signed agreements.",
  "content_body": "Ethiopia and Turkiye Strengthen Ties.\r\n\r\nArticle: ...",
  "content_type": "news",
  "category": "SERVICE",
  "tags": [],
  "featured_images": ["https://example.com/a.jpg"],
  "published_at": null,
  "view_count": 0,
  "author": "Updated Admin",
  "target_apps": ["my_gov_connect"],
  "extra_data": {}
};

Map<String, dynamic> alert(String category, {String? contentType}) => {
      "id": 1,
      "title": "Some alert",
      "summary": "Short text",
      "content_body": "Long text",
      "content_type": contentType ?? "emergency",
      "category": category,
      "featured_images": [],
      "published_at": "2025-11-12T11:54:36Z",
      "extra_data": {}
    };

void main() {
  group('news', () {
    final c = ContentJson(newsWithNullDate);

    test('reads the backend field names', () {
      expect(c.title, startsWith('President'));
      expect(c.summary, startsWith('Article: Prime Minister'));
      expect(c.body, startsWith('Ethiopia and Turkiye'));
      expect(c.category, 'SERVICE');
      expect(c.author, 'Updated Admin');
      expect(c.images, ['https://example.com/a.jpg']);
    });

    test('a null published_at does not crash and shows no fake date', () {
      expect(c.publishedAt, isNull);
      expect(c.dateLabel, isNull);
      expect(c.timeLabel, isNull);
      expect(c.timeAgo, 'Recently');
    });
  });

  group('alerts', () {
    test('type comes from category, not from content_type', () {
      expect(ContentJson(alert('EMERGENCY')).alertType, 'emergency');
      expect(ContentJson(alert('WEATHER')).alertType, 'weather');
      expect(ContentJson(alert('SERVICE')).alertType, 'service');
    });

    test('an alert with no category falls back to content_type, then service', () {
      expect(ContentJson({...alert(''), 'category': null}).alertType, 'emergency');
      expect(ContentJson({'title': 'x'}).alertType, 'service');
    });

    test('an explicit alert_type (top level or extra_data) wins', () {
      expect(ContentJson({...alert('SERVICE'), 'alert_type': 'weather'}).alertType, 'weather');
      expect(
        ContentJson({...alert('SERVICE'), 'extra_data': {'alert_type': 'emergency'}}).alertType,
        'emergency',
      );
    });

    test('location and evacuation centers can come from extra_data', () {
      final c = ContentJson({
        ...alert('EMERGENCY'),
        'extra_data': {
          'location': 'Addis Ababa',
          'evacuation_centers': ['School A', {'name': 'Hall B'}],
        },
      });
      expect(c.location, 'Addis Ababa');
      expect(c.evacuationCenters, ['School A', 'Hall B']);
    });

    test('missing location and centers are empty, not "Unknown"', () {
      final c = ContentJson(alert('EMERGENCY'));
      expect(c.location, '');
      expect(c.evacuationCenters, isEmpty);
    });

    test('relative media paths are resolved against the backend address', () {
      final images = ContentJson({'featured_image': '/media/news/a.jpg'}).images;
      expect(images, hasLength(1));
      expect(images.first, endsWith('/media/news/a.jpg'));
      expect(images.first, startsWith('http'));
    });

    test('empty images stay empty (no placeholder)', () {
      expect(ContentJson(alert('EMERGENCY')).images, isEmpty);
    });
  });

  group('flexibility', () {
    test('nothing throws on empty or odd input', () {
      for (final input in [null, 5, 'text', <String, dynamic>{}, []]) {
        final c = ContentJson(input);
        expect(c.title, 'Untitled');
        expect(c.images, isEmpty);
        expect(c.alertType, 'service');
        expect(c.timeAgo, 'Recently');
      }
    });

    test('old field names still work', () {
      final c = ContentJson({
        'title': 'T',
        'description': 'D',
        'body': 'B',
        'image': 'https://example.com/x.png',
        'created_at': '2025-01-01T00:00:00Z',
      });
      expect(c.summary, 'D');
      expect(c.body, 'B');
      expect(c.images, ['https://example.com/x.png']);
      expect(c.publishedAt, isNotNull);
    });

    test('a category object is read by name; a missing body falls back to the summary', () {
      final c = ContentJson({'summary': 'S', 'category': {'name': 'Health'}});
      expect(c.category, 'Health');
      expect(c.body, 'S');
    });

    test('list responses in any shape', () {
      expect(extractList([1, 2]), hasLength(2));
      expect(extractList({'results': [1]}), hasLength(1));
      expect(extractList({'data': [1, 2, 3]}), hasLength(3));
      expect(extractList({'detail': 'x'}), isEmpty);
      expect(extractList(null), isEmpty);
    });
  });
}

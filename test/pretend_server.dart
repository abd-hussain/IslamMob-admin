import 'dart:async';
import 'dart:convert';

import 'package:islam_mob_admin/hijri.dart';
import 'package:islam_mob_admin/quran_copy.dart';
import 'package:islam_mob_admin/settings.dart';
import 'package:islam_mob_admin/transport.dart';

const development = PanelSettings(
  environment: 'development',
  api: 'http://localhost:8000',
);
const production = PanelSettings(
  environment: 'production',
  api: 'https://api.example.org',
);

const email = 'admin@example.org';
const password = 'a-development-password';

ApiResponse reply(int status, [Object? json]) =>
    ApiResponse(status, json == null ? '' : jsonEncode(json));

String hash(String digit) => digit * 64;

/// A copy object with every field, as in `docs/api.md` section 5. The file
/// addresses point elsewhere on purpose: the panel must not follow them.
Map<String, Object?> copyJson(
  String id, {
  String state = 'draft',
  String name = 'Example Mushaf',
  String description = 'Short description',
  String language = 'en',
  String? riwayah,
  int position = 1,
  String file = '1',
  int? pageCount = 600,
  String? preview = 'a',
  Map<String, Object?>? review,
  String? replacedBy,
  bool? replacementComing,
}) {
  final published = !['draft', 'checked'].contains(state);
  return {
    'id': id,
    'name': name,
    'description': description,
    'language': language,
    'riwayah': riwayah,
    'preview_url': preview == null
        ? null
        : 'https://elsewhere.example.org/preview.jpg',
    'pdf': {
      'url': 'https://elsewhere.example.org/copy.pdf',
      'size_bytes': 104857600,
      'page_count': pageCount,
      'sha256': hash(file),
    },
    'preview_file': preview == null ? null : '${hash(preview)}.jpg',
    'pdf_file': '${hash(file)}.pdf',
    'sorah_to_page_numbers': {
      for (var n = 1; n <= 114; n++) 'quranSorahName$n': n + 1,
    },
    'juz_to_page_numbers': {for (var n = 1; n <= 30; n++) '$n': n * 20},
    'position': position,
    'hidden': state != 'published',
    'state': state,
    'revision': 3,
    'review': review,
    'published_at': published ? '2026-12-28T12:05:00Z' : null,
    'withdrawn_at': state == 'withdrawn' ? '2026-12-28T12:30:00Z' : null,
    'replaced_by': replacedBy,
    'replacement_coming': replacementComing,
    'updated_at': '2026-12-28T12:00:00Z',
  };
}

/// The backend as `docs/api.md` describes it, as far as these tests need it.
class PretendServer {
  PretendServer({this.environment = 'development'});

  String environment;
  bool down = false;
  final requests = <ApiRequest>[];

  /// Given instead of the usual answer, by `METHOD /path`.
  final answers = <String, FutureOr<ApiResponse> Function()>{};

  String? _token;
  int _signIns = 0;

  /// What is saved for each platform, as `GET /v1/admin/app-settings` gives it.
  final settings = <String, Map<String, Object?>?>{'ios': null, 'android': null};
  int _saves = 0;

  /// Saves past the panel, as another window or a script would.
  void fill(
    String platform,
    String latest,
    String minimum, {
    bool correctsPrayerTimes = false,
  }) {
    settings[platform] = {
      'latest_version': latest,
      'min_supported_version': minimum,
      'corrects_prayer_times': correctsPrayerTimes,
      'updated_at': '2026-12-29T12:00:${'${_saves++}'.padLeft(2, '0')}Z',
    };
  }

  /// The body of each settings save that was sent, in order.
  List<Object?> get saved => [
    for (final request in requests)
      if (request.method == 'PUT') jsonDecode(request.body! as String),
  ];

  /// The Quran copies by id, as `GET /v1/admin/mushafs` gives them.
  final copies = <String, Map<String, Object?>>{};

  /// Puts copies on the server past the panel.
  void hold(List<Map<String, Object?>> held) {
    for (final copy in held) {
      copies[copy['id']! as String] = copy;
    }
  }

  /// The names of the uploaded files. Those of [copyJson] are there already.
  final files = <String>{
    '${hash('1')}.pdf',
    '${hash('2')}.pdf',
    '${hash('a')}.jpg',
    '${hash('b')}.jpg',
  };
  int _uploads = 0;

  ApiResponse _upload(ApiRequest request) {
    final ending = const {
      'application/pdf': 'pdf',
      'image/jpeg': 'jpg',
      'image/png': 'png',
      'image/webp': 'webp',
    }[request.headers['Content-Type']];
    if (ending == null) return reply(415, {'detail': 'Wrong type'});
    final sha256 = '${++_uploads}'.padLeft(64, 'e');
    files.add('$sha256.$ending');
    return reply(201, {
      'name': '$sha256.$ending',
      'url': 'https://elsewhere.example.org/$sha256.$ending',
      'size_bytes': (request.body! as PickedFile).size,
      if (ending == 'pdf') 'page_count': 600,
      'sha256': sha256,
    });
  }

  /// The state of a copy that is not withdrawn, as the server works it out.
  static String _state(Map<String, Object?> copy) {
    if (copy['published_at'] == null) {
      final review = copy['review'] as Map?;
      return review?['result'] == 'passed' ? 'checked' : 'draft';
    }
    return copy['hidden']! as bool ? 'hidden' : 'published';
  }

  /// The rules of the backend's `app/mushafs.py` for `PUT`.
  ApiResponse _put(String id, ApiRequest request) {
    final sent = jsonDecode(request.body! as String) as Map<String, Object?>;
    const fields = {
      'name',
      'description',
      'language',
      'preview_file',
      'pdf_file',
      'sorah_to_page_numbers',
      'juz_to_page_numbers',
      'position',
    };
    bool pages(Object? value, List<String> keys) =>
        value is Map &&
        value.length == keys.length &&
        keys.every((key) => value[key] is int) &&
        [for (final key in keys) value[key] as int].indexed.every(
          (page) =>
              page.$2 >= (page.$1 == 0 ? 1 : value[keys[page.$1 - 1]] as int),
        );
    bool text(Object? value, int longest) =>
        value is String &&
        value.trim().isNotEmpty &&
        value.runes.length <= longest;
    final old = copies[id];
    final position = sent['position'];
    // Left out, the saved riwayah stays.
    final riwayah = sent.containsKey('riwayah')
        ? sent['riwayah']
        : old?['riwayah'];
    if (!{...fields, 'riwayah'}.containsAll(sent.keys) ||
        !fields.every(sent.containsKey) ||
        riwayah != null && !text(riwayah, 100) ||
        !text(sent['name'], 100) ||
        (!text(sent['description'], 500) &&
            old?['description'] != sent['description']) ||
        !const ['ar', 'en'].contains(sent['language']) ||
        !files.contains(sent['preview_file']) &&
            old?['preview_file'] != sent['preview_file'] ||
        !files.contains(sent['pdf_file']) &&
            old?['pdf_file'] != sent['pdf_file'] ||
        !pages(sent['sorah_to_page_numbers'], surahKeys) ||
        !pages(sent['juz_to_page_numbers'], juzKeys) ||
        position is! int ||
        position < 1 ||
        position > 1000 ||
        old == null && !RegExp(r'^[a-z0-9][a-z0-9_-]{2,39}$').hasMatch(id)) {
      return reply(422, {'detail': []});
    }
    final content = fields.difference({'position'});
    final sameContent =
        old != null &&
        content.every((key) => jsonEncode(old[key]) == jsonEncode(sent[key]));
    final relabelled = old != null && old['riwayah'] != riwayah;
    if (old != null && old['published_at'] != null) {
      if (!sameContent || relabelled && old['state'] == 'withdrawn') {
        return reply(409, {'detail': 'A published copy is never changed'});
      }
      if (relabelled && old['state'] == 'published') {
        return reply(409, {
          'detail': 'Hide the copy before changing its riwayah',
        });
      }
      if (position != old['position'] || relabelled) {
        old['position'] = position;
        old['riwayah'] = riwayah;
        if (relabelled) old['review'] = null;
        old['revision'] = (old['revision']! as int) + 1;
      }
      return reply(200, old);
    }
    final sha256 = (sent['pdf_file']! as String).split('.').first;
    final copy = <String, Object?>{
      'id': id,
      ...sent,
      'riwayah': riwayah,
      'preview_url': 'https://elsewhere.example.org/preview.jpg',
      'pdf': {
        'url': 'https://elsewhere.example.org/copy.pdf',
        'size_bytes': 2048,
        'page_count': old != null && old['pdf_file'] == sent['pdf_file']
            ? (old['pdf'] as Map)['page_count']
            : 600,
        'sha256': sha256,
      },
      'hidden': true,
      'revision': old == null ? 1 : (old['revision']! as int) + 1,
      'review': sameContent && !relabelled ? old['review'] : null,
      'published_at': null,
      'withdrawn_at': null,
      'replaced_by': null,
      'replacement_coming': null,
      'updated_at': '2026-12-29T13:00:00Z',
    };
    copy['state'] = _state(copy);
    copies[id] = copy;
    return reply(old == null ? 201 : 200, copy);
  }

  /// The rules of the backend's `app/mushafs.py` for a review.
  ApiResponse _review(String id, ApiRequest request) {
    final sent = jsonDecode(request.body! as String) as Map;
    final copy = copies[id];
    if (copy == null) return reply(404, {'detail': 'No such copy'});
    if (sent['revision'] != copy['revision']) {
      return reply(409, {
        'detail': 'The copy has changed since you looked at it: load it again',
      });
    }
    final state = copy['state']! as String;
    if (state == 'withdrawn') return reply(409, {'detail': 'Withdrawn'});
    if (state == 'published' && copy['review'] != null) {
      return reply(409, {'detail': 'Hide the copy before reviewing it again'});
    }
    // Only a `passed` review checks the start pages, and only with a count.
    final pages = (copy['pdf'] as Map)['page_count'] as int?;
    final starts = [
      ...(copy['sorah_to_page_numbers']! as Map).values,
      ...(copy['juz_to_page_numbers']! as Map).values,
    ].cast<int>();
    if (sent['result'] == 'passed' &&
        pages != null &&
        starts.any((page) => page > pages)) {
      return reply(409, {
        'detail':
            'A start page is past the end of the PDF, which has $pages pages',
      });
    }
    final next = <String, Object?>{
      ...copy,
      'review': {
        'result': sent['result'],
        'date': sent['date'],
        'note': sent['note'],
      },
      'revision': (copy['revision']! as int) + 1,
      if (state == 'published' && sent['result'] == 'failed') 'hidden': true,
    };
    next['state'] = _state(next);
    copies[id] = next;
    return reply(200, next);
  }

  ApiResponse _change(String id, String action, ApiRequest request) {
    final old = copies[id];
    if (old == null) return reply(404);
    ApiResponse conflict(String why) => reply(409, {'detail': why});
    final sent = request.body == null
        ? null
        : jsonDecode(request.body! as String) as Map;
    final next = {...old, 'revision': (old['revision']! as int) + 1};
    const now = '2026-12-29T12:45:00Z';
    if (action == 'publish' || action == 'withdraw') {
      if (sent?['revision'] != old['revision']) return conflict('Old revision');
    } else if (sent != null) {
      return reply(422);
    }
    switch (action) {
      case 'delete':
        if (old['published_at'] != null) {
          return conflict('A copy that was published is never deleted');
        }
        copies.remove(id);
        return reply(204);
      case 'hide':
        if (old['published_at'] == null) {
          return conflict('This copy was never published');
        }
        if (old['state'] != 'published') return reply(200, old);
        next['hidden'] = true;
        next['state'] = 'hidden';
      case 'publish':
        if (old['state'] == 'withdrawn') {
          return conflict('A withdrawn copy is never shown again');
        }
        if ((old['review'] as Map?)?['result'] != 'passed') {
          return conflict('The copy needs a passed review first');
        }
        final needs = copies.values.any(
          (c) => c['state'] == 'withdrawn' && c['pdf_file'] == old['pdf_file'],
        );
        if (sent?['confirm_pdf_sha256'] !=
            (needs ? (old['pdf'] as Map)['sha256'] : null)) {
          return conflict('Wrong PDF confirmation');
        }
        next['hidden'] = false;
        next['state'] = 'published';
        next['published_at'] ??= now;
      case 'withdraw':
        if (old['published_at'] == null || sent?['confirm_id'] != id) {
          return conflict('Never published or wrong confirmation');
        }
        final target = sent!['replaced_by'];
        if (sent.length != 4 ||
            !sent.containsKey('replaced_by') ||
            sent['replacement_coming'] is! bool ||
            target == id ||
            target != null &&
                (sent['replacement_coming'] != true ||
                    !copies.containsKey(target))) {
          return reply(422);
        }
        final replacement = copies[target];
        if (replacement != null &&
            (replacement['state'] != 'published' ||
                (replacement['review'] as Map?)?['result'] != 'passed')) {
          return conflict(
            'The replacement must be published, with a passed review',
          );
        }
        next['hidden'] = true;
        next['state'] = 'withdrawn';
        next['withdrawn_at'] ??= now;
        next['replaced_by'] = target;
        next['replacement_coming'] = sent['replacement_coming'];
      default:
        return reply(404);
    }
    copies[id] = next;
    return reply(200, next);
  }

  /// The body of each request of [method] to a path with [part], decoded.
  List<Object?> sent(String method, String part) => [
    for (final request in requests)
      if (request.method == method && request.url.path.contains(part))
        request.body == null ? null : jsonDecode(request.body! as String),
  ];

  /// The Hijri authorities by `CC/id`, as the server holds them.
  final hijri =
      <String, ({String nameEn, String nameAr, Map<String, String> months})>{};

  /// The server's day, in UTC.
  DateTime today = DateTime.utc(2026, 12, 30);

  /// Puts an authority on the server past the panel.
  void announce(
    String country,
    String id, {
    String? nameEn,
    String nameAr = 'جهة للمثال',
    Map<String, String> months = const {},
  }) {
    hijri['$country/$id'] = (
      nameEn: nameEn ?? id,
      nameAr: nameAr,
      months: {...months},
    );
  }

  /// `GET /v1/hijri`, ordered as the server orders it.
  ApiResponse _announced() {
    final countries = <String, List<Object>>{};
    for (final key in hijri.keys.toList()..sort()) {
      final [country, id] = key.split('/');
      final authority = hijri[key]!;
      countries.putIfAbsent(country, () => []).add({
        'id': id,
        'name_ar': authority.nameAr,
        'name_en': authority.nameEn,
        'months': [
          for (final month in authority.months.keys.toList()..sort())
            {'month': month, 'starts_on': authority.months[month]},
        ],
      });
    }
    return reply(200, {
      'countries': [
        for (final MapEntry(:key, :value) in countries.entries)
          {'country': key, 'authorities': value},
      ],
    });
  }

  /// The rules of the backend's `app/hijri.py`.
  ApiResponse _hijri(List<String> path, ApiRequest request) {
    final [country, id] = [path[3], path[4]];
    final key = '$country/$id';
    final old = hijri[key];
    final sent = request.body == null
        ? null
        : jsonDecode(request.body! as String) as Map;
    if (path.length == 5) {
      if (request.method == 'PUT') {
        if (sent!.length != 2) return reply(422, {'detail': []});
        announce(
          country,
          id,
          nameEn: sent['name_en'] as String,
          nameAr: sent['name_ar'] as String,
          months: old?.months ?? const {},
        );
        return reply(old == null ? 201 : 200, {
          'country': country,
          'id': id,
          ...sent,
        });
      }
      if (old == null) return reply(404, {'detail': 'No such authority'});
      if (old.months.isNotEmpty) {
        return reply(409, {
          'detail': 'This authority has months: remove them first',
        });
      }
      hijri.remove(key);
      return reply(204);
    }

    final month = HijriMonth.parse(path[6]);
    if (request.method == 'DELETE') {
      return old?.months.remove(month.code) == null
          ? reply(404, {'detail': 'Nothing is saved for this month'})
          : reply(204);
    }
    ApiResponse refused(String why) => reply(422, {
      'detail': [
        {
          'type': 'value_error',
          'loc': ['body', 'starts_on'],
          'msg': why,
        },
      ],
    });
    final day = parseDay(sent!['starts_on'] as String);
    if (sent.length != 1 || day == null) return refused('A day');
    if (day.isAfter(today.add(const Duration(days: 2)))) {
      return refused('Not announced yet: at most 2 days after today (UTC)');
    }
    if (day.difference(month.calculatedStart).inDays.abs() > 3) {
      return refused('${month.code} cannot start on this day');
    }
    if (old == null) return reply(404, {'detail': 'No such authority'});
    for (final (beside, sign, word) in [
      (month.plus(-1), 1, 'later'),
      (month.plus(1), -1, 'earlier'),
    ]) {
      final other = old.months[beside.code];
      if (other == null) continue;
      final days = day.difference(parseDay(other)!).inDays * sign;
      if (days != 29 && days != 30) {
        return reply(409, {
          'detail':
              '${beside.code} starts on $other: ${month.code} starts 29 or 30 '
              'days $word',
        });
      }
    }
    final created = !old.months.containsKey(month.code);
    old.months[month.code] = sent['starts_on'] as String;
    return reply(created ? 201 : 200, {
      'country': country,
      'authority': id,
      'month': month.code,
      'starts_on': sent['starts_on'],
    });
  }

  /// The server's own rules, as in the backend's `app/app_settings.py`.
  ApiResponse save(String platform, ApiRequest request) {
    final sent = jsonDecode(request.body! as String) as Map;
    final latest = sent['latest_version'];
    final minimum = sent['min_supported_version'];
    final correctsPrayerTimes = sent.containsKey('corrects_prayer_times')
        ? sent['corrects_prayer_times']
        : false;
    final confirm = sent['confirm_min_supported_version'];
    bool version(Object? value) =>
        value is String && RegExp(r'^[0-9]\.[0-9]\.[0-9]$').hasMatch(value);
    const fields = [
      'latest_version',
      'min_supported_version',
      'corrects_prayer_times',
      'confirm_min_supported_version',
    ];
    if (sent.keys.any((key) => !fields.contains(key)) ||
        !version(latest) ||
        !version(minimum) ||
        correctsPrayerTimes is! bool ||
        (confirm != null && !version(confirm)) ||
        (minimum as String).compareTo(latest as String) > 0) {
      return reply(422, {'detail': []});
    }
    final old = settings[platform];
    final higher =
        old == null ||
        minimum.compareTo(old['min_supported_version']! as String) > 0;
    if (higher && confirm != minimum) {
      return reply(409, {
        'detail':
            'Confirm the higher minimum version: everyone below it must update',
      });
    }
    fill(platform, latest, minimum, correctsPrayerTimes: correctsPrayerTimes);
    return reply(200, {'platform': platform, ...settings[platform]!});
  }

  /// `METHOD /path` of everything that was asked, in order.
  List<String> get routes => [
    for (final request in requests) '${request.method} ${request.url.path}',
  ];

  /// As `create-admin` does: every token stops working.
  void endSessions() => _token = null;

  /// `METHOD /path` whose work is done, but whose answer never arrives.
  final lost = <String>{};

  Future<ApiResponse> send(ApiRequest request) async {
    requests.add(request);
    if (down) throw StateError('secret detail');
    final route = '${request.method} ${request.url.path}';
    if (answers[route] case final answer?) return answer();
    final answer = _serve(route, request);
    if (lost.contains(route)) throw StateError('the answer was lost');
    return answer;
  }

  ApiResponse _serve(String route, ApiRequest request) {
    if (route == 'GET /health') {
      return reply(200, {'status': 'ok', 'environment': environment});
    }
    if (route == 'POST /v1/admin/login') {
      final sent = jsonDecode(request.body! as String) as Map;
      if (sent.length != 2) return reply(422, {'detail': []});
      if (sent['email'] != email || sent['password'] != password) {
        return reply(401, {'detail': 'Wrong email or password'});
      }
      _token = 'token-${++_signIns}';
      return reply(200, {
        'token': _token,
        'expires_at': '2026-12-29T20:00:00Z',
      });
    }
    // Public: the server asks for no sign-in.
    if (route == 'GET /v1/hijri') return _announced();
    if (_token == null || request.headers['Authorization'] != 'Bearer $_token') {
      return reply(401, {'detail': 'Sign in again'});
    }
    switch (route) {
      case 'POST /v1/admin/logout':
        _token = null;
        return reply(204);
      case 'GET /v1/admin/app-settings':
        return reply(200, settings);
      case 'PUT /v1/admin/app-settings/ios':
        return save('ios', request);
      case 'PUT /v1/admin/app-settings/android':
        return save('android', request);
      case 'GET /v1/admin/mushafs':
        return reply(200, {'mushafs': copies.values.toList()});
      case 'POST /v1/admin/files':
        return _upload(request);
    }
    final path = request.url.pathSegments;
    if (path.length >= 5 && path[2] == 'hijri') return _hijri(path, request);
    if (path.length >= 4 && path[2] == 'mushafs') {
      if (request.method == 'PUT' && path.length == 4) {
        return _put(path[3], request);
      }
      if (request.method == 'DELETE' && path.length == 4) {
        return _change(path[3], 'delete', request);
      }
      if (request.method == 'POST' && path.length == 5) {
        if (path[4] == 'review') return _review(path[3], request);
        return _change(path[3], path[4], request);
      }
    }
    return reply(404, {'detail': 'Not found'});
  }
}

import 'dart:async';
import 'dart:convert';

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
  void fill(String platform, String latest, String minimum) {
    settings[platform] = {
      'latest_version': latest,
      'min_supported_version': minimum,
      'updated_at': '2026-12-29T12:00:${'${_saves++}'.padLeft(2, '0')}Z',
    };
  }

  /// The body of each settings save that was sent, in order.
  List<Object?> get saved => [
    for (final request in requests)
      if (request.method == 'PUT') jsonDecode(request.body!),
  ];

  /// The server's own rules, as in the backend's `app/app_settings.py`.
  ApiResponse save(String platform, ApiRequest request) {
    final sent = jsonDecode(request.body!) as Map;
    final latest = sent['latest_version'];
    final minimum = sent['min_supported_version'];
    final confirm = sent['confirm_min_supported_version'];
    bool version(Object? value) =>
        value is String && RegExp(r'^[0-9]\.[0-9]\.[0-9]$').hasMatch(value);
    const fields = [
      'latest_version',
      'min_supported_version',
      'confirm_min_supported_version',
    ];
    if (sent.keys.any((key) => !fields.contains(key)) ||
        !version(latest) ||
        !version(minimum) ||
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
    fill(platform, latest, minimum);
    return reply(200, {'platform': platform, ...settings[platform]!});
  }

  /// `METHOD /path` of everything that was asked, in order.
  List<String> get routes => [
    for (final request in requests) '${request.method} ${request.url.path}',
  ];

  /// As `create-admin` does: every token stops working.
  void endSessions() => _token = null;

  Future<ApiResponse> send(ApiRequest request) async {
    requests.add(request);
    if (down) throw StateError('secret detail');
    final route = '${request.method} ${request.url.path}';
    if (answers[route] case final answer?) return answer();

    if (route == 'GET /health') {
      return reply(200, {'status': 'ok', 'environment': environment});
    }
    if (route == 'POST /v1/admin/login') {
      final sent = jsonDecode(request.body!) as Map;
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
        return reply(200, {'mushafs': <Object>[]});
    }
    return reply(404, {'detail': 'Not found'});
  }
}

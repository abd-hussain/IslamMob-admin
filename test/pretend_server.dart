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
        return reply(200, {'ios': null, 'android': null});
      case 'PUT /v1/admin/app-settings/ios':
        return reply(200, {'platform': 'ios'});
    }
    return reply(404, {'detail': 'Not found'});
  }
}

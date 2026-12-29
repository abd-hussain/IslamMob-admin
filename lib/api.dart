import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'server_check.dart';
import 'settings.dart';
import 'transport.dart';

/// What went wrong, in words for the founder.
class ApiError implements Exception {
  const ApiError(this.message, {this.status});

  final String message;

  /// The server's status, or null when it did not answer.
  final int? status;

  @override
  String toString() => message;
}

enum Session {
  signedOut,
  signedIn,

  /// Signed in before, but the token no longer works. The pages stay as they
  /// are, out of sight, until the admin signs in again.
  ended,
}

/// Every call to the backend. It holds the token in memory only.
class Api extends ChangeNotifier {
  Api({required this.settings, required this.send, required this.server});

  static const sessionLength = Duration(hours: 8);
  static const _wait = Duration(seconds: 30);

  /// A Quran file can be hundreds of MB.
  static const _uploadWait = Duration(minutes: 30);
  static const _json = 'application/json';
  static const _mayHaveSaved =
      'It may have saved: reload and check before you try again.';
  static const _uploadAgain =
      'Try the upload again: the server keeps the same file only once.';

  final PanelSettings settings;
  final Send send;
  final ServerCheck server;

  Session get session => _session;
  Session _session = Session.signedOut;

  /// Grows with every sign-in.
  int get signIns => _signIns;
  int _signIns = 0;

  /// Something to say on the sign-in page after a sign-out.
  String? get notice => _notice;
  String? _notice;

  String? _token;
  Timer? _expiry;

  Future<void> signIn(String email, String password) async {
    await _confirmServer('Your password was not sent.');
    final answer = await _request(
      'POST',
      '/v1/admin/login',
      contentType: _json,
      body: jsonEncode({'email': email, 'password': password}),
      noAnswer: 'No answer from the server. Try again.',
      serverFault: 'Try again.',
    );
    if (answer.status != 200) {
      throw answer.status == 401
          ? const ApiError('Wrong email or password.', status: 401)
          : _error(answer, serverFault: 'Try again.');
    }
    final body = _decode(answer, 'Try again.');
    if (body case {'token': final String token} when token.isNotEmpty) {
      _token = token;
      _notice = null;
      _session = Session.signedIn;
      _signIns++;
      _expiry?.cancel();
      _expiry = Timer(sessionLength, _end);
      notifyListeners();
      return;
    }
    throw const ApiError('The panel cannot read the server\'s answer.');
  }

  /// Forgets the token and closes every page, also when the server cannot be
  /// told.
  Future<void> signOut() async {
    String? notice;
    if (_token != null) {
      try {
        await change('POST', '/v1/admin/logout');
      } on ApiError catch (error) {
        // 401: the server had ended it already.
        if (error.status != 401) {
          notice =
              'Signed out here, but the server could not be told. '
              'That sign-in ends by itself within 8 hours.';
        }
      }
    }
    _forget();
    _notice = notice;
    _session = Session.signedOut;
    notifyListeners();
  }

  /// Reads. Gives the decoded JSON.
  Future<Object?> get(String path) async {
    final token = _requireToken();
    const fault = 'Try again.';
    final answer = await _request(
      'GET',
      path,
      token: token,
      noAnswer: 'No answer from the server. $fault',
      serverFault: fault,
    );
    return _result(answer, token, fault);
  }

  /// Anything that changes the server. The server is confirmed first, and the
  /// call is never repeated by itself.
  Future<Object?> change(
    String method,
    String path, {
    Map<String, Object?>? body,
  }) => _change(
    method,
    path,
    contentType: body == null ? null : _json,
    body: body == null ? null : jsonEncode(body),
    wait: _wait,
    noAnswer: 'No answer from the server. $_mayHaveSaved',
    serverFault: _mayHaveSaved,
  );

  /// Sends a file, which is itself the body. A change like any other.
  Future<Object?> upload(String path, PickedFile file, String contentType) =>
      _change(
        'POST',
        path,
        contentType: contentType,
        body: file,
        wait: _uploadWait,
        noAnswer: 'No answer from the server. $_uploadAgain',
        serverFault: _uploadAgain,
      );

  Future<Object?> _change(
    String method,
    String path, {
    required String? contentType,
    required Object? body,
    required Duration wait,
    required String noAnswer,
    required String serverFault,
  }) async {
    _requireToken();
    await _confirmServer('Nothing was sent.');
    // The sign-in can have ended while the server was asked.
    final token = _requireToken();
    final answer = await _request(
      method,
      path,
      token: token,
      contentType: contentType,
      body: body,
      wait: wait,
      noAnswer: noAnswer,
      serverFault: serverFault,
    );
    return _result(answer, token, serverFault);
  }

  /// Throws unless the server still names this environment. For a page that
  /// reads before it changes; [change] asks by itself.
  Future<void> confirmServer() => _confirmServer('Nothing was sent.');

  @override
  void dispose() {
    _expiry?.cancel();
    super.dispose();
  }

  String _requireToken() =>
      _token ??
      (throw const ApiError(
        'Your sign-in ended. Sign in again. Nothing was sent.',
        status: 401,
      ));

  Future<void> _confirmServer(String consequence) async {
    if (!await server.confirm()) {
      throw ApiError(
        'The ${settings.environment} server could not be confirmed. '
        '$consequence',
      );
    }
  }

  Future<ApiResponse> _request(
    String method,
    String path, {
    String? token,
    String? contentType,
    Object? body,
    Duration wait = _wait,
    required String noAnswer,
    required String serverFault,
  }) async {
    try {
      return await Future.sync(
        () => send(
          ApiRequest(
            method,
            settings.url(path),
            headers: {
              if (token != null) 'Authorization': 'Bearer $token',
              if (contentType != null) 'Content-Type': contentType,
            },
            body: body,
          ),
        ),
      ).timeout(wait);
    } catch (_) {
      // The browser's own words can name addresses and are no help.
      throw ApiError(noAnswer);
    }
  }

  Object? _result(ApiResponse answer, String token, String serverFault) {
    if (answer.status == 401) {
      // A late answer to an old token must not end a newer sign-in.
      if (token == _token) _end();
      throw const ApiError(
        'Your sign-in ended. Sign in again. Nothing was changed.',
        status: 401,
      );
    }
    if (answer.status < 200 || answer.status >= 300) {
      throw _error(answer, serverFault: serverFault);
    }
    return _decode(answer, serverFault);
  }

  Object? _decode(ApiResponse answer, String serverFault) {
    if (answer.body.isEmpty) return null;
    try {
      return jsonDecode(answer.body);
    } on FormatException {
      throw ApiError(
        'The panel cannot read the server\'s answer. $serverFault',
        status: answer.status,
      );
    }
  }

  ApiError _error(ApiResponse answer, {required String serverFault}) {
    final status = answer.status;
    Object? detail;
    try {
      if (jsonDecode(answer.body) case {'detail': final Object? value}) {
        detail = value;
      }
    } on FormatException {
      // A 500, or something between the panel and the server, has no JSON.
    }
    final text = detail is String ? detail : null;
    final message = switch (status) {
      400 => text ?? 'The upload was cut off. Nothing was kept.',
      404 => 'Not found. It may have been removed: reload.',
      409 => text ?? 'The server refused this change. Nothing was changed.',
      413 => 'This is too large for the server. Nothing was saved.',
      415 =>
        'The server does not accept this file: the type is not allowed, or '
            'the content does not match it. Nothing was saved.',
      422 => _wrongFields(detail),
      429 =>
        'Too many wrong sign-in tries. Wait 15 minutes from the first one.',
      503 =>
        'No admin account has been made on the server yet. On the server\'s '
            'computer, run ./scripts.sh create-admin.',
      >= 500 => 'The server had a problem ($status). $serverFault',
      _ => 'The server answered with code $status.',
    };
    return ApiError(message, status: status);
  }

  /// Only the field and `msg`: `input` and `ctx` can hold a password.
  String _wrongFields(Object? detail) {
    final lines = [
      if (detail is List)
        for (final wrong in detail)
          if (wrong case {'loc': final List loc, 'msg': final String msg})
            '${loc.where((part) => part != 'body').join('.')}: $msg',
    ];
    return lines.isEmpty
        ? 'Some fields are wrong. Nothing was saved.'
        : lines.join('\n');
  }

  void _forget() {
    _token = null;
    _expiry?.cancel();
    _expiry = null;
  }

  void _end() {
    _forget();
    _session = Session.ended;
    notifyListeners();
  }
}

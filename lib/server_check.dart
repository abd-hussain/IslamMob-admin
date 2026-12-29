import 'package:flutter/foundation.dart';

import 'health.dart';
import 'settings.dart';
import 'transport.dart';

enum ServerState { checking, same, unreachable, other }

/// Is the server at [settings] the environment this panel was built for?
/// Asked at the start, before sign-in and before every change.
class ServerCheck extends ChangeNotifier {
  ServerCheck(this.settings, this.send);

  final PanelSettings settings;
  final Send send;

  ServerState get state => _state;
  ServerState _state = ServerState.checking;

  /// What the server called itself, when [state] is [ServerState.other].
  String? get named => _named;
  String? _named;

  int _latest = 0;

  /// Asks `GET /health`. True only when this very answer names the same
  /// environment. [showLoading] replaces the page with a spinner meanwhile.
  Future<bool> confirm({bool showLoading = false}) async {
    final number = ++_latest;
    if (showLoading) {
      _state = ServerState.checking;
      notifyListeners();
    }
    var result = ServerState.unreachable;
    String? named;
    try {
      final answer = await Future.sync(
        () => send(ApiRequest('GET', settings.healthUrl)),
      ).timeout(const Duration(seconds: 10));
      if (answer.status == 200) {
        named = environmentFromHealth(answer.body);
        result = named == settings.environment
            ? ServerState.same
            : ServerState.other;
      }
    } catch (_) {
      // No answer, or not the answer of /health.
    }
    // An older, slower check must not overwrite what a newer one found.
    if (number == _latest) {
      _state = result;
      _named = named;
      notifyListeners();
    }
    return result == ServerState.same;
  }
}

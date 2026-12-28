import 'dart:convert';

import 'settings.dart';

/// The environment named in the answer of `GET /health`.
/// Throws when the answer is anything else.
String environmentFromHealth(String body) {
  if (jsonDecode(body) case {
    'status': 'ok',
    'environment': final String environment,
  } when PanelSettings.environments.contains(environment)) {
    return environment;
  }
  throw const FormatException('Not an answer of GET /health');
}

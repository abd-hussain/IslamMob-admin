import 'dart:js_interop';

import 'health.dart';

@JS('fetch')
external JSPromise<_Response> _fetch(JSString url, _Options options);

extension type _Options._(JSObject _) implements JSObject {
  external factory _Options({String cache});
}

extension type _Response._(JSObject _) implements JSObject {
  external bool get ok;
  external JSPromise<JSString> text();
}

/// Asks the server which environment it is. No sign-in, nothing is sent.
Future<String> fetchServerEnvironment(Uri health) async {
  final response = await _fetch(
    health.toString().toJS,
    _Options(cache: 'no-store'),
  ).toDart;
  if (!response.ok) throw StateError('GET /health failed');
  return environmentFromHealth((await response.text().toDart).toDart);
}

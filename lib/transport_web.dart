import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'transport.dart';

@JS('fetch')
external JSPromise<_Response> _fetch(JSString url, JSObject options);

extension type _Response._(JSObject _) implements JSObject {
  external int get status;
  external JSPromise<JSString> text();
}

@JS('open')
external void _open(JSString url, JSString target, JSString features);

/// Opens a public file in a new tab. That tab cannot reach the panel.
void openInNewTab(Uri url) => _open(
  url.toString().toJS,
  '_blank'.toJS,
  'noopener,noreferrer'.toJS,
);

/// The browser's own `fetch`. Nothing is cached, no cookie is sent, and a
/// redirect fails, so the token and the password go only to the set address.
Future<ApiResponse> sendRequest(ApiRequest request) async {
  final headers = JSObject();
  for (final MapEntry(:key, :value) in request.headers.entries) {
    headers[key] = value.toJS;
  }
  final options = JSObject()
    ..['method'] = request.method.toJS
    ..['headers'] = headers
    ..['cache'] = 'no-store'.toJS
    ..['credentials'] = 'omit'.toJS
    ..['redirect'] = 'error'.toJS
    ..['referrerPolicy'] = 'no-referrer'.toJS;
  if (request.body case final body?) options['body'] = body.toJS;

  final response = await _fetch(request.url.toString().toJS, options).toDart;
  return ApiResponse(response.status, (await response.text().toDart).toDart);
}

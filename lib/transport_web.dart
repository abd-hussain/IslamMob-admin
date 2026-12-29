import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'transport.dart';

@JS('document')
external _Document get _document;

extension type _Document._(JSObject _) implements JSObject {
  external _Input createElement(String tag);
  external _Element get body;
}

extension type _Element._(JSObject _) implements JSObject {
  external void append(JSObject child);
}

extension type _Input._(JSObject _) implements JSObject {
  external set type(String value);
  external set accept(String value);
  external set hidden(bool value);
  external set onchange(JSFunction listener);
  external set oncancel(JSFunction listener);
  external _Files? get files;
  external void click();
  external void remove();
}

extension type _Files._(JSObject _) implements JSObject {
  external _File? item(int index);
}

extension type _File._(JSObject _) implements JSObject {
  external String get name;
  external int get size;
  external _File slice(int start, int end);
  external JSPromise<JSArrayBuffer> arrayBuffer();
}

/// A [PickedFile] with the browser's own `File`.
class BrowserFile extends PickedFile {
  const BrowserFile._(
    this._file,
    super.name, {
    required super.size,
    required super.start,
  });

  final _File _file;
}

/// The browser's file window. It opens only straight from a click, so nothing
/// may be awaited before this is called.
Future<PickedFile?> pickFile(String accept) {
  final chosen = Completer<PickedFile?>();
  final input = _document.createElement('input')
    ..type = 'file'
    ..accept = accept
    ..hidden = true;

  Future<void> done() async {
    final file = input.files?.item(0);
    input.remove();
    if (chosen.isCompleted) return;
    if (file == null) return chosen.complete(null);
    try {
      final start = await file.slice(0, 16).arrayBuffer().toDart;
      chosen.complete(
        BrowserFile._(
          file,
          file.name,
          size: file.size,
          start: start.toDart.asUint8List(),
        ),
      );
    } catch (error) {
      chosen.completeError(error);
    }
  }

  input
    ..onchange = ((JSAny? _) {
      done();
    }).toJS
    ..oncancel = ((JSAny? _) {
      done();
    }).toJS;
  _document.body.append(input);
  input.click();
  return chosen.future;
}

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
  switch (request.body) {
    case null:
      break;
    case final String text:
      options['body'] = text.toJS;
    case final BrowserFile file:
      options['body'] = file._file;
    default:
      throw ArgumentError('A body the browser cannot send');
  }

  final response = await _fetch(request.url.toString().toJS, options).toDart;
  return ApiResponse(response.status, (await response.text().toDart).toDart);
}

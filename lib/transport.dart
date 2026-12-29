/// One request to the server. The browser sends it; tests answer it themselves.
class ApiRequest {
  const ApiRequest(
    this.method,
    this.url, {
    this.headers = const {},
    this.body,
  });

  final String method;
  final Uri url;
  final Map<String, String> headers;

  /// Text, or a [PickedFile] whose content is the body.
  final Object? body;
}

/// A file the founder chose. Its content stays in the browser, so a large one is
/// not copied into the panel.
class PickedFile {
  const PickedFile(this.name, {required this.size, required this.start});

  final String name;
  final int size;

  /// The first bytes, which say what kind of file it is.
  final List<int> start;
}

/// Asks for one file of the types in [accept]. Null when none was chosen.
typedef PickFile = Future<PickedFile?> Function(String accept);

class ApiResponse {
  const ApiResponse(this.status, [this.body = '']);

  final int status;
  final String body;
}

/// Gives the server's answer, whatever its status. Throws when there is none.
typedef Send = Future<ApiResponse> Function(ApiRequest request);

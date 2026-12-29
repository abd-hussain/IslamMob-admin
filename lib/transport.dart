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
  final String? body;
}

class ApiResponse {
  const ApiResponse(this.status, [this.body = '']);

  final int status;
  final String body;
}

/// Gives the server's answer, whatever its status. Throws when there is none.
typedef Send = Future<ApiResponse> Function(ApiRequest request);

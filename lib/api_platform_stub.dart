class ApiResponse {
  final int status;
  final String? body;

  const ApiResponse(this.status, this.body);
}

Future<ApiResponse> request(
  String url, {
  required String method,
  required Map<String, String> requestHeaders,
  String? body,
}) =>
    throw UnsupportedError('API requests are available only in the web application.');

String? readLocal(String key) => null;
void writeLocal(String key, String value) {}
void removeLocal(String key) {}

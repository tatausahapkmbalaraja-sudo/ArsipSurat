import 'dart:html' as html;

import 'api_platform_stub.dart';

Future<ApiResponse> request(
  String url, {
  required String method,
  required Map<String, String> requestHeaders,
  String? body,
}) async {
  final response = await html.HttpRequest.request(
    url,
    method: method,
    requestHeaders: requestHeaders,
    sendData: body,
  );
  return ApiResponse(response.status, response.responseText);
}

String? readLocal(String key) => html.window.localStorage[key];
void writeLocal(String key, String value) => html.window.localStorage[key] = value;
void removeLocal(String key) => html.window.localStorage.remove(key);

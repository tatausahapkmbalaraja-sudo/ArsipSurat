import 'dart:async';
import 'dart:convert';

import 'config.dart';
import 'api_platform_stub.dart'
    if (dart.library.html) 'api_platform_web.dart' as platform;

class ApiException implements Exception {
  final String message;
  final String? code;

  const ApiException(this.message, {this.code});

  @override
  String toString() => message;
}

class ApiClient {
  String? _token;
  Map<String, dynamic>? _user;
  final _authChanges = StreamController<void>.broadcast();

  Stream<void> get onAuthChange => _authChanges.stream;
  Map<String, dynamic>? get currentUser => _user;
  bool get isAuthenticated => _token != null && _user != null;

  void restoreSession() {
    _token = platform.readLocal('arsip_token');
    final user = platform.readLocal('arsip_user');
    if (user != null) {
      try {
        _user = Map<String, dynamic>.from(jsonDecode(user) as Map);
      } on FormatException {
        signOut();
      } on TypeError {
        signOut();
      }
    }
    if (_token == null || _user == null) signOut();
  }

  Future<dynamic> get(String path, {Map<String, String?> query = const {}}) =>
      _request('GET', path, query: query);

  Future<dynamic> post(String path, [Object? body]) =>
      _request('POST', path, body: body);

  Future<dynamic> patch(String path, [Object? body]) =>
      _request('PATCH', path, body: body);

  Future<dynamic> delete(String path) => _request('DELETE', path);

  Future<dynamic> _request(
    String method,
    String path, {
    Map<String, String?> query = const {},
    Object? body,
  }) async {
    final uri = Uri.parse('${AppConfig.apiBaseUrl}$path').replace(
      queryParameters: {
        ...Uri.parse('${AppConfig.apiBaseUrl}$path').queryParameters,
        ...{for (final e in query.entries) if (e.value != null) e.key: e.value!},
      },
    );
    final headers = <String, String>{'Accept': 'application/json'};
    if (_token != null) headers['Authorization'] = 'Bearer $_token';
    if (body != null) headers['Content-Type'] = 'application/json';
    final response = await platform.request(
      uri.toString(),
      method: method,
      requestHeaders: headers,
      body: body == null ? null : jsonEncode(body),
    );
    final text = response.body ?? '';
    dynamic data;
    if (text.isNotEmpty) {
      try {
        data = jsonDecode(text);
      } on FormatException {
        throw ApiException('Respons server tidak valid.');
      }
    }
    if (response.status < 200 || response.status >= 300) {
      if (response.status == 401 && _token != null) signOut();
      final error = data is Map ? data : const {};
      throw ApiException(
        (error['error'] ?? 'Permintaan gagal (${response.status}).').toString(),
        code: error['code']?.toString(),
      );
    }
    return data;
  }

  Future<void> signInWithPassword({required String email, required String password}) async {
    final result = Map<String, dynamic>.from(
      await post('/auth/login', {'email': email, 'password': password}) as Map,
    );
    _token = result['token'] as String;
    _user = Map<String, dynamic>.from(result['user'] as Map);
    platform.writeLocal('arsip_token', _token!);
    platform.writeLocal('arsip_user', jsonEncode(_user));
    _authChanges.add(null);
  }

  void signOut() {
    _token = null;
    _user = null;
    platform.removeLocal('arsip_token');
    platform.removeLocal('arsip_user');
    _authChanges.add(null);
  }
}

final api = ApiClient();

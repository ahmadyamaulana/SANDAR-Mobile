import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

class ApiResult {
  final bool ok;
  final String message;
  final Map<String, dynamic>? user;
  final Map<String, dynamic> data;
  ApiResult(this.ok, this.message, [this.user, this.data = const {}]);
}

class ApiService {
  static const baseUrl = 'https://sandar-production.up.railway.app/api/v1';
  static const _storage = FlutterSecureStorage();

  static Future<String?> getToken() => _storage.read(key: 'token');

  static Future<Map<String, String>> authHeaders() async {
    final token = await getToken();
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  static Future<ApiResult> _request(String method, String path,
      {Map<String, dynamic>? body, bool saveToken = false}) async {
    try {
      final uri = Uri.parse('$baseUrl/$path');
      final headers = await authHeaders();
      final enc = body == null ? null : jsonEncode(body);
      late http.Response res;
      switch (method) {
        case 'POST':
          res = await http.post(uri, headers: headers, body: enc);
          break;
        case 'PUT':
          res = await http.put(uri, headers: headers, body: enc);
          break;
        case 'PATCH':
          res = await http.patch(uri, headers: headers, body: enc);
          break;
        case 'DELETE':
          res = await http.delete(uri, headers: headers);
          break;
        default:
          res = await http.get(uri, headers: headers);
      }

      Map<String, dynamic> data = {};
      try {
        final d = jsonDecode(res.body);
        if (d is Map<String, dynamic>) data = d;
      } catch (_) {}

      if (res.statusCode >= 200 && res.statusCode < 300) {
        if (saveToken && data['token'] != null) {
          await _storage.write(key: 'token', value: data['token'].toString());
        }
        final u = data['user'];
        return ApiResult(
          true,
          data['message']?.toString() ?? 'Berhasil',
          u is Map ? Map<String, dynamic>.from(u) : null,
          data,
        );
      }

      String msg = data['message']?.toString() ?? 'Terjadi kesalahan (${res.statusCode})';
      final errs = data['errors'];
      if (errs is Map && errs.isNotEmpty) {
        final first = errs.values.first;
        if (first is List && first.isNotEmpty) msg = first.first.toString();
      }
      return ApiResult(false, msg, null, data);
    } catch (e, stackTrace) {
        print('API ERROR: $e');
        print('STACK TRACE: $stackTrace');

        return ApiResult(false, 'Error API: $e');
    }
  }

  static Future<ApiResult> get(String path) => _request('GET', path);
  static Future<ApiResult> post(String path, [Map<String, dynamic>? body]) =>
      _request('POST', path, body: body ?? {});
  static Future<ApiResult> put(String path, Map<String, dynamic> body) =>
      _request('PUT', path, body: body);
  static Future<ApiResult> patch(String path, Map<String, dynamic> body) =>
      _request('PATCH', path, body: body);
  static Future<ApiResult> delete(String path) => _request('DELETE', path);

  static Future<ApiResult> login(String email, String password) =>
      _request('POST', 'login',
          body: {'email': email, 'password': password}, saveToken: true);

  static Future<ApiResult> register(String name, String email, String password) =>
      _request('POST', 'register',
          body: {'name': name, 'email': email, 'password': password, 'role': 'buyer'},
          saveToken: true);

  static Future<void> logout() async {
    try {
      await _request('POST', 'logout', body: {});
    } finally {
      await _storage.delete(key: 'token');
    }
  }
}

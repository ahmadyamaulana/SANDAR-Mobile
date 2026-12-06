import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

class ApiResult {
  final bool ok;
  final String message;
  final Map<String, dynamic>? user;
  ApiResult(this.ok, this.message, [this.user]);
}

class ApiService {
  static const baseUrl = 'https://sandar-production.up.railway.app/api/v1';
  static const _storage = FlutterSecureStorage();

  static Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      };

  static Future<String?> getToken() => _storage.read(key: 'token');

  static Future<Map<String, String>> authHeaders() async {
    final token = await getToken();
    return {..._headers, if (token != null) 'Authorization': 'Bearer $token'};
  }

  static Future<ApiResult> _send(String path, Map<String, dynamic> body) async {
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/$path'),
        headers: _headers,
        body: jsonEncode(body),
      );
      final data = jsonDecode(res.body) as Map<String, dynamic>;

      if (res.statusCode == 200 || res.statusCode == 201) {
        await _storage.write(key: 'token', value: data['token']);
        return ApiResult(true, data['message'] ?? 'Berhasil',
            data['user'] as Map<String, dynamic>?);
      }

      String msg = data['message'] ?? 'Terjadi kesalahan';
      if (data['errors'] is Map && (data['errors'] as Map).isNotEmpty) {
        msg = ((data['errors'] as Map).values.first as List).first.toString();
      }
      return ApiResult(false, msg);
    } catch (e) {
      return ApiResult(false, 'Tidak bisa terhubung ke server');
    }
  }

  static Future<ApiResult> login(String email, String password) =>
      _send('login', {'email': email, 'password': password});

  static Future<ApiResult> register(String name, String email, String password) =>
      _send('register',
          {'name': name, 'email': email, 'password': password, 'role': 'buyer'});

  static Future<void> logout() async {
    try {
      await http.post(Uri.parse('$baseUrl/logout'), headers: await authHeaders());
    } finally {
      await _storage.delete(key: 'token');
    }
  }
}

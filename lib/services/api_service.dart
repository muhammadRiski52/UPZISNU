import 'dart:async';
import 'dart:convert';


import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'image_compress_service.dart';

/// Node.js API client. Configure with --dart-define=API_BASE_URL=https://api.example.com
/// Never place database credentials, JWT signing secrets, or service-role keys here.
class ApiService {
  ApiService._();

  static const _configuredBaseUrl = String.fromEnvironment('API_BASE_URL');
  static String? _token;
  static http.Client _client = http.Client();

  static String get baseUrl => _configuredBaseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
  static bool get configured => baseUrl.isNotEmpty;
  static bool get authenticated => _token != null;

  static void setHttpClientForTesting(http.Client client) {
    _client = client;
  }

  static void logout() => _token = null;

  static Uri _uri(String path, [Map<String, Object?> query = const {}]) {
    if (!configured) throw StateError('API_BASE_URL belum dikonfigurasi.');
    final uri = Uri.parse('$baseUrl$path');
    return uri.replace(queryParameters: {
      ...uri.queryParameters,
      for (final entry in query.entries)
        if (entry.value != null) entry.key: '${entry.value}',
    });
  }

  static Map<String, String> _headers({bool auth = false}) => {
        'Accept': 'application/json',
        if (auth && _token != null) 'Authorization': 'Bearer $_token',
      };

  static Future<dynamic> _decode(http.Response response) async {
    dynamic body;
    try {
      body = response.body.isEmpty ? null : jsonDecode(response.body);
    } catch (_) {
      body = null;
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = body is Map && body['error'] is String
          ? body['error'] as String
          : 'Permintaan API gagal (${response.statusCode}).';
      if (response.statusCode == 401) _token = null;
      throw ApiException(response.statusCode, message);
    }
    return body;
  }

  static Future<dynamic> get(String path,
      {Map<String, Object?> query = const {}, bool auth = false}) async {
    final response = await _client
        .get(_uri(path, query), headers: _headers(auth: auth))
        .timeout(const Duration(seconds: 30));
    return _decode(response);
  }

  static Future<dynamic> post(String path,
      {Object? body, bool auth = false}) async {
    final response = await _client
        .post(_uri(path),
            headers: {
              ..._headers(auth: auth),
              if (body != null) 'Content-Type': 'application/json',
            },
            body: body == null ? null : jsonEncode(body))
        .timeout(const Duration(seconds: 30));
    return _decode(response);
  }

  static Future<dynamic> patch(String path,
      {Object? body, bool auth = true}) async {
    final response = await _client
        .patch(_uri(path),
            headers: {
              ..._headers(auth: auth),
              if (body != null) 'Content-Type': 'application/json',
            },
            body: body == null ? null : jsonEncode(body))
        .timeout(const Duration(seconds: 30));
    return _decode(response);
  }

  static Future<dynamic> put(String path,
      {Object? body, bool auth = true}) async {
    final response = await _client
        .put(_uri(path),
            headers: {
              ..._headers(auth: auth),
              if (body != null) 'Content-Type': 'application/json',
            },
            body: body == null ? null : jsonEncode(body))
        .timeout(const Duration(seconds: 30));
    return _decode(response);
  }

  static Future<dynamic> delete(String path, {bool auth = true}) async {
    final response = await _client
        .delete(_uri(path), headers: _headers(auth: auth))
        .timeout(const Duration(seconds: 30));
    return _decode(response);
  }

  static Future<Map<String, dynamic>> login(
      String username, String password) async {
    final result = await post('/api/auth/login',
        body: {'username': username.trim(), 'password': password}, auth: false);
    if (result is! Map || result['token'] is! String || result['profile'] is! Map) {
      throw const FormatException('Respons login API tidak valid.');
    }
    _token = result['token'] as String;
    return Map<String, dynamic>.from(result['profile'] as Map);
  }

  static Future<void> logoutRemote() async {
    try {
      if (_token != null) await post('/api/auth/logout');
    } finally {
      _token = null;
    }
  }

  static Future<Map<String, dynamic>> me() async {
    final result = await get('/api/auth/me', auth: true);
    return Map<String, dynamic>.from(result['profile'] as Map);
  }

  static Future<List<Map<String, dynamic>>> rows(String path,
      {Map<String, Object?> query = const {}, bool auth = false}) async {
    final result = await get(path, query: query, auth: auth);
    if (result is! Map || result['data'] is! List) {
      throw const FormatException('Format daftar API tidak valid.');
    }
    return List<Map<String, dynamic>>.from(result['data'] as List);
  }

  static Future<void> registerWargaFcmToken(String token) async {
    await post('/api/public/fcm-token', body: {'token': token}, auth: false);
  }

  static Future<void> unregisterWargaFcmToken(String token) async {
    await post('/api/public/fcm-token/remove', body: {'token': token}, auth: false);
  }

  static Future<Map<String, dynamic>> confirmDistribution({
    required String mustahiqId,
    required Uint8List photo,
    num nominalUang = 0,
    num nominalBeras = 0,
  }) async {
    final compressed = await ImageCompressService.compressImageBytes(photo);
    final request = http.MultipartRequest(
        'POST', _uri('/api/staff/mustahiq/$mustahiqId/distribution'));
    request.headers.addAll(_headers(auth: true));
    request.fields['nominal_uang'] = '$nominalUang';
    request.fields['nominal_beras'] = '$nominalBeras';
    request.files.add(http.MultipartFile.fromBytes('file', compressed,
        filename: 'proof.jpg', contentType: MediaType('image', 'jpeg')));
    final streamed = await _client.send(request).timeout(const Duration(seconds: 60));
    final response = await http.Response.fromStream(streamed);
    final result = await _decode(response);
    return Map<String, dynamic>.from(result['data'] as Map);
  }

  static String? photoUrl(String? path) {
    if (path == null || path.isEmpty || !configured) return null;
    return '$baseUrl/uploads/${path.split('/').map(Uri.encodeComponent).join('/')}';
  }

  static String error(Object error) =>
      error is ApiException ? error.message : error.toString();

  @visibleForTesting
  static void clearForTesting() {
    _token = null;
    _client.close();
    _client = http.Client();
  }
}

class ApiException implements Exception {
  const ApiException(this.statusCode, this.message);
  final int statusCode;
  final String message;

  @override
  String toString() => message;
}

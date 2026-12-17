import 'dart:convert';

import 'package:ezakatnu/services/api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  const baseUrl = 'https://api.test.invalid';
  group('ApiService', () {
    tearDown(ApiService.clearForTesting);

    test('login stores bearer token and returns profile', () async {
      Uri? requestedUri;
      Map<String, String>? requestedHeaders;
      String? requestBody;
      ApiService.setHttpClientForTesting(MockClient((request) async {
        requestedUri = request.url;
        requestedHeaders = request.headers;
        requestBody = request.body;
        return http.Response(
          jsonEncode({
            'token': 'jwt-test-token',
            'profile': {'id': 'u-1', 'role': 'amil'},
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }));

      final profile = await ApiService.login('  test-user  ', 'password');
      expect(requestedUri!.path, '/api/auth/login');
      expect(requestedHeaders!['authorization'], isNull);
      expect(jsonDecode(requestBody!), {
        'username': 'test-user',
        'password': 'password',
      });
      expect(profile['role'], 'amil');
      expect(ApiService.authenticated, isTrue);
    });

    test('authenticated requests send bearer token', () async {
      var authHeader = '';
      ApiService.setHttpClientForTesting(MockClient((request) async {
        authHeader = request.headers['authorization'] ?? '';
        if (request.url.path == '/api/auth/login') {
          return http.Response(
              jsonEncode({'token': 'abc', 'profile': {'id': 'u', 'role': 'amil'}}),
              200);
        }
        return http.Response(jsonEncode({'profile': {'id': 'u'}}), 200);
      }));

      await ApiService.login('user', 'secret');
      final profile = await ApiService.me();
      expect(authHeader, 'Bearer abc');
      expect(profile['id'], 'u');
    });

    test('401 clears token and returns API message', () async {
      ApiService.setHttpClientForTesting(MockClient((request) async {
        if (request.url.path == '/api/auth/login') {
          return http.Response(
              jsonEncode({'token': 'abc', 'profile': {'id': 'u'}}), 200);
        }
        return http.Response(jsonEncode({'error': 'Sesi habis'}), 401);
      }));

      await ApiService.login('user', 'secret');
      await expectLater(ApiService.me(), throwsA(isA<ApiException>()));
      expect(ApiService.authenticated, isFalse);
    });

    test('rows passes query and parses data envelope', () async {
      Uri? requestedUri;
      ApiService.setHttpClientForTesting(MockClient((request) async {
        requestedUri = request.url;
        return http.Response(jsonEncode({'data': [{'id': 7}]}), 200);
      }));

      final rows = await ApiService.rows('/api/public/mustahiq',
          query: {'posko_id': 7});
      expect(requestedUri!.queryParameters['posko_id'], '7');
      expect(rows.single['id'], 7);
    });

    test('malformed data envelope throws FormatException', () async {
      ApiService.setHttpClientForTesting(MockClient((request) async =>
          http.Response(jsonEncode({'items': []}), 200)));
      await expectLater(
          ApiService.rows('/api/public/mustahiq'), throwsA(isA<FormatException>()));
    });
  });
}

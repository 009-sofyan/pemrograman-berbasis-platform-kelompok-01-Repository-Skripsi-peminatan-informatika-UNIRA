import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile/services/api_service.dart';

void main() {
  test(
    'katalog memakai loopback USB di Android dan localhost di web',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      const override = String.fromEnvironment('API_BASE_URL');
      final defaultHost = kIsWeb
          ? 'http://localhost:3000'
          : 'http://127.0.0.1:3000';
      final server = override.isEmpty
          ? defaultHost
          : override.trim().replaceFirst(RegExp(r'/+$'), '');
      final client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.toString(), '$server/api/skripsi/public');
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'total': 1,
              'data': [
                {
                  'id': 7,
                  'judul': 'Analisis café',
                  'fileUrl': '/api/skripsi/7/download',
                },
              ],
            }),
          ),
          200,
        );
      });
      final item = (await ApiService.getSkripsi(client: client)).single;
      expect(item.judul, 'Analisis café');
      expect(ApiService.pdfUrl(item), '$server/api/skripsi/7/download');
    },
  );

  group('diagnostik login', () {
    const password = 'sandi-fixture';
    const token = 'token-fixture';
    const email = 'fixture@example.test';
    late List<String> logs;

    setUp(() {
      logs = [];
      final original = debugPrint;
      debugPrint = (message, {wrapWidth}) => logs.add(message ?? '');
      addTearDown(() => debugPrint = original);
    });

    Future<Map<String, dynamic>> login(MockClient client) => ApiService.login(
      email: email,
      password: password,
      role: 'mahasiswa',
      client: client,
    );

    test('mengirim JSON login, hanya URL dan status yang dicatat', () async {
      final client = MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/api/auth/login');
        expect(jsonDecode(request.body), {
          'email': email,
          'password': password,
          'role': 'mahasiswa',
        });
        return http.Response(
          jsonEncode({
            'user': {'email': email, 'role': 'mahasiswa'},
            'token': token,
          }),
          200,
        );
      });
      expect((await login(client))['token'], token);
      expect(
        logs.last,
        contains('POST ${ApiService.baseUrl}/auth/login -> HTTP 200'),
      );
      for (final secret in [password, token, email]) {
        expect(logs.join('\n'), isNot(contains(secret)));
      }
    });

    test('mencatat sebab transport tanpa membocorkan isi request', () async {
      final client = MockClient((_) async {
        throw http.ClientException('Connection refused (errno 111) $password');
      });
      await expectLater(login(client), throwsA(isA<ApiException>()));
      expect(logs.last, contains('Connection refused (errno 111)'));
      expect(logs.join('\n'), isNot(contains(password)));
    });

    test('respons 401 tetap terpisah dari kegagalan koneksi', () async {
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode({'message': 'Email atau password salah'}),
          401,
        ),
      );
      await expectLater(login(client), throwsA(isA<UnauthorizedException>()));
      expect(logs.last, contains('HTTP 401'));
    });
  });
}

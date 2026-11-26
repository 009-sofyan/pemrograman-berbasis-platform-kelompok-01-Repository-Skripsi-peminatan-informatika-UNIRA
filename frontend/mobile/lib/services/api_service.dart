import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/skripsi.dart';

/// Error yang membawa pesan siap tampil ke pengguna.
class ApiException implements Exception {
  ApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Sesi/token tidak valid atau sudah kedaluwarsa.
class UnauthorizedException extends ApiException {
  UnauthorizedException([
    super.message = 'Sesi kamu sudah berakhir. Silakan masuk kembali.',
  ]);
}

class ApiService {
  static const Duration _timeout = Duration(seconds: 15);

  /// Alamat server bisa dioverride tanpa mengubah kode, misalnya untuk HP
  /// fisik atau server staging:
  ///
  /// `flutter run --dart-define=API_BASE_URL=http://192.168.1.10:3000`
  static const String _overrideBaseUrl = String.fromEnvironment('API_BASE_URL');

  static String get serverUrl {
    if (_overrideBaseUrl.trim().isNotEmpty) {
      return _overrideBaseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    }

    if (kIsWeb) {
      return 'http://localhost:3000';
    }

    if (defaultTargetPlatform == TargetPlatform.android) {
      // 10.0.2.2 adalah alias "localhost PC" dari Android Emulator.
      // Untuk HP fisik pakai --dart-define=API_BASE_URL=<IP LAN PC>
      // atau jalankan `adb reverse tcp:3000 tcp:3000`.
      return 'http://10.0.2.2:3000';
    }

    return 'http://localhost:3000';
  }

  static String get baseUrl => '$serverUrl/api';

  /// Mengambil data katalog skripsi publik.
  static Future<List<Skripsi>> getSkripsi({http.Client? client}) async {
    final body = await _get('/skripsi/public', client: client);
    final data = body['data'];

    if (data is! List) {
      throw ApiException('Format data katalog dari server tidak dikenali.');
    }

    return data
        .whereType<Map<String, dynamic>>()
        .map(Skripsi.fromJson)
        .toList();
  }

  /// Login pengguna. Mengembalikan body respons berisi `token` dan `user`.
  static Future<Map<String, dynamic>> login({
    required String email,
    required String password,
    required String role,
    http.Client? client,
  }) async {
    final httpClient = client ?? http.Client();
    final uri = Uri.parse('$baseUrl/auth/login');

    try {
      final response = await httpClient
          .post(
            uri,
            headers: {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'email': email.trim().toLowerCase(),
              'password': password,
              'role': role,
            }),
          )
          .timeout(_timeout);

      final body = _handleResponse(response);

      if (body['token'] == null || body['user'] is! Map<String, dynamic>) {
        throw ApiException('Respons login dari server tidak lengkap.');
      }

      return body;
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException(
        'Koneksi ke server terlalu lama. Periksa jaringan lalu coba lagi.',
      );
    } catch (error) {
      throw ApiException(pesanRamah(error));
    } finally {
      if (client == null) httpClient.close();
    }
  }

  /// Mengambil profil pengguna yang sedang login.
  static Future<Map<String, dynamic>> me({
    required String token,
    http.Client? client,
  }) async {
    final body = await _get('/auth/me', token: token, client: client);
    final user = body['user'];

    if (user is! Map<String, dynamic>) {
      throw ApiException('Respons profil dari server tidak lengkap.');
    }

    return user;
  }

  /// Mengambil pengajuan skripsi milik mahasiswa yang sedang login.
  /// Mengembalikan `null` bila belum ada pengajuan.
  static Future<Skripsi?> getMySkripsi({
    required String token,
    http.Client? client,
  }) async {
    final body = await _get('/skripsi/saya', token: token, client: client);
    final data = body['data'];

    if (data == null) return null;

    if (data is! Map<String, dynamic>) {
      throw ApiException('Format data pengajuan tidak dikenali.');
    }

    return Skripsi.fromJson(data);
  }

  /// Mengubah path relatif dari API (mis. `/uploads/covers/x.jpg`) menjadi
  /// URL lengkap. URL absolut dikembalikan apa adanya.
  static String assetUrl(String? path) {
    if (path == null || path.trim().isEmpty) return '';

    final trimmed = path.trim();
    final uri = Uri.tryParse(trimmed);

    if (uri != null && uri.hasScheme) return trimmed;

    return Uri.parse('$serverUrl/').resolve(trimmed).toString();
  }

  /// URL unduhan PDF publik untuk sebuah skripsi.
  static String pdfUrl(Skripsi skripsi) => assetUrl(skripsi.fileUrl);

  /// Menerjemahkan error teknis menjadi pesan yang ramah untuk pengguna.
  static String pesanRamah(Object error) {
    final teks = error.toString();

    if (teks.contains('TimeoutException')) {
      return 'Koneksi ke server terlalu lama. Periksa jaringan lalu coba lagi.';
    }

    if (teks.contains('SocketException') ||
        teks.contains('Connection refused') ||
        teks.contains('Failed host lookup') ||
        teks.contains('ClientException') ||
        teks.contains('Connection closed')) {
      return 'Tidak dapat terhubung ke server. Pastikan backend sudah berjalan '
          'dan alamat API sudah benar.';
    }

    if (teks.contains('FormatException')) {
      return 'Respons dari server tidak dapat dibaca.';
    }

    return 'Terjadi kesalahan saat menghubungi server. Silakan coba lagi.';
  }

  static Future<Map<String, dynamic>> _get(
    String path, {
    String? token,
    http.Client? client,
  }) async {
    final httpClient = client ?? http.Client();
    final uri = Uri.parse('$baseUrl$path');

    try {
      final response = await httpClient
          .get(uri, headers: _headers(token: token))
          .timeout(_timeout);

      return _handleResponse(response);
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException(
        'Koneksi ke server terlalu lama. Periksa jaringan lalu coba lagi.',
      );
    } catch (error) {
      throw ApiException(pesanRamah(error));
    } finally {
      if (client == null) httpClient.close();
    }
  }

  static Map<String, String> _headers({String? token}) {
    return {
      'Accept': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  static Map<String, dynamic> _handleResponse(http.Response response) {
    final body = _decodeObject(response.body);

    if (response.statusCode == 401) {
      throw UnauthorizedException(
        body['message']?.toString() ??
            'Sesi kamu sudah berakhir. Silakan masuk kembali.',
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        body['message']?.toString() ??
            'Permintaan gagal (HTTP ${response.statusCode}).',
      );
    }

    return body;
  }

  static Map<String, dynamic> _decodeObject(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {
      // Biarkan kosong; pemanggil akan memakai pesan default.
    }
    return <String, dynamic>{};
  }
}

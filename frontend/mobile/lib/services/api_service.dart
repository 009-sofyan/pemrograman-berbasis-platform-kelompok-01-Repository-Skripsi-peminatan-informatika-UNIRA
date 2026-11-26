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
  static Future<List<Skripsi>> getSkripsi() async {
    final uri = Uri.parse('$baseUrl/skripsi/public');

    try {
      final response = await http.get(uri).timeout(_timeout);

      if (response.statusCode != 200) {
        final body = _decodeObject(response.body);
        throw ApiException(
          body['message']?.toString() ??
              'Gagal memuat katalog (HTTP ${response.statusCode}).',
        );
      }

      final body = _decodeObject(response.body);
      final data = body['data'];

      if (data is! List) {
        throw ApiException('Format data katalog dari server tidak dikenali.');
      }

      return data
          .whereType<Map<String, dynamic>>()
          .map(Skripsi.fromJson)
          .toList();
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException(
        'Koneksi ke server terlalu lama. Periksa jaringan lalu coba lagi.',
      );
    } catch (error) {
      throw ApiException(pesanRamah(error));
    }
  }

  /// Login pengguna. Mengembalikan body respons berisi `token` dan `user`.
  static Future<Map<String, dynamic>> login({
    required String email,
    required String password,
    required String role,
  }) async {
    final uri = Uri.parse('$baseUrl/auth/login');

    try {
      final response = await http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'email': email.trim().toLowerCase(),
              'password': password,
              'role': role,
            }),
          )
          .timeout(_timeout);

      final body = _decodeObject(response.body);

      if (response.statusCode != 200) {
        throw ApiException(
          body['message']?.toString() ??
              'Login gagal (HTTP ${response.statusCode}).',
        );
      }

      if (body['token'] == null || body['user'] == null) {
        throw ApiException('Respons login dari server tidak lengkap.');
      }

      return body;
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException('Koneksi ke server terlalu lama. Coba lagi.');
    } catch (error) {
      throw ApiException(pesanRamah(error));
    }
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

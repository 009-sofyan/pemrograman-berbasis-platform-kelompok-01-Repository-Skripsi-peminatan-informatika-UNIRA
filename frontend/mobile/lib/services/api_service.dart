import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../models/dashboard.dart';
import '../models/mahasiswa.dart';
import '../models/parse.dart';
import '../models/peminatan.dart';
import '../models/registration.dart';
import '../models/simat_link.dart';
import '../models/verification_queue.dart';
import '../models/simat_login.dart';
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
  static const Duration _uploadTimeout = Duration(seconds: 60);

  /// Override saat build, misalnya `http://10.0.2.2:3000` untuk emulator.
  static const String _overrideBaseUrl = String.fromEnvironment('API_BASE_URL');

  static String get serverUrl {
    if (_overrideBaseUrl.trim().isNotEmpty) {
      return _overrideBaseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    }
    // Di HP, ADB reverse meneruskan loopback perangkat ke port 3000 PC.
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://127.0.0.1:3000';
    }

    return 'http://localhost:3000';
  }

  static String get baseUrl => '$serverUrl/api';

  /// Mengambil data katalog skripsi publik.
  static Future<List<Skripsi>> getSkripsi({http.Client? client}) async {
    final body = await _request('/skripsi/public', client: client);
    return _bacaDaftarSkripsi(body);
  }

  /// Login pengguna. Mengembalikan body respons berisi `token` dan `user`.
  static Future<Map<String, dynamic>> login({
    required String email,
    required String password,
    required String role,
    http.Client? client,
  }) async {
    final body = await _request(
      '/auth/login',
      method: 'POST',
      client: client,
      jsonBody: {
        'email': email.trim().toLowerCase(),
        'password': password,
        'role': role,
      },
    );
    final token = body['token'];
    if (token is! String ||
        token.trim().isEmpty ||
        body['user'] is! Map<String, dynamic>) {
      throw ApiException('Respons login dari server tidak lengkap.');
    }
    if (body['user']['role'] != role) {
      throw ApiException('Peran akun dari server tidak sesuai dengan pilihan.');
    }
    return body;
  }

  /// Memeriksa kesiapan login SIMAT UNIRA.
  ///
  /// Backend tidak membocorkan alamat atau kode program studi SIMAT. Nilai
  /// yang dipakai aplikasi hanya `enabled`, `mode`, dan `prodiConfigured`.
  static Future<Map<String, dynamic>> getSimatConfig({
    http.Client? client,
  }) async {
    return _request('/auth/simat/config', client: client);
  }

  /// Login mahasiswa memakai NIM dan password SIMAT UNIRA.
  ///
  /// Aplikasi hanya mengirim kredensial ke backend Repository; API SIMAT tidak
  /// pernah dipanggil langsung dari perangkat. Password dan token SIMAT tidak
  /// pernah disimpan. Respons sukses berisi JWT Repository.
  static Future<SimatLoginResult> loginSimat({
    required String nim,
    required String password,
    http.Client? client,
  }) async {
    final body = await _request(
      '/auth/simat/login',
      method: 'POST',
      client: client,
      jsonBody: {'nim': nim.trim(), 'password': password},
      // 202/424/403 bukan kegagalan transport. Body-nya dibaca agar aplikasi
      // dapat membedakan pending, profil belum terverifikasi, dan peninjauan.
      rawStatuses: const {200, 202, 401, 403, 424},
    );

    final token = body['token'];
    final user = body['user'];

    if (token is String &&
        token.trim().isNotEmpty &&
        user is Map<String, dynamic>) {
      return SimatLoginResult.active(token: token, user: user);
    }

    final message = body['message']?.toString().trim() ?? '';

    if (body['pending'] == true) {
      return SimatLoginResult.pending(message);
    }

    if (body['verified'] == false) {
      return SimatLoginResult.unverified(message);
    }

    // 401/403 dari backend: kredensial salah atau akun perlu peninjauan.
    final lower = message.toLowerCase();
    if (lower.contains('password') && lower.contains('salah')) {
      throw ApiException(
        message.isEmpty ? 'NIM atau password SIMAT salah.' : message,
      );
    }

    return SimatLoginResult.review(message);
  }

  /// Mendaftarkan akun mahasiswa baru.
  ///
  /// Backend selalu membuat akun dengan role `mahasiswa` dan status
  /// `PENDING_VERIFICATION`; role/status tidak pernah dikirim dari aplikasi.
  /// Mengembalikan pesan dari server untuk ditampilkan ke pengguna.
  static Future<String> register({
    required String nama,
    required String email,
    required String password,
    http.Client? client,
  }) async {
    final body = await _request(
      '/auth/register',
      method: 'POST',
      client: client,
      jsonBody: {
        'nama': nama.trim(),
        'email': email.trim().toLowerCase(),
        'password': password,
      },
    );

    final message = body['message']?.toString().trim();
    if (message != null && message.isNotEmpty) return message;
    return 'Pendaftaran diterima, menunggu verifikasi Tendik.';
  }

  /// Mengambil profil pengguna yang sedang login.
  static Future<Map<String, dynamic>> me({
    required String token,
    http.Client? client,
  }) async {
    final body = await _request('/auth/me', token: token, client: client);
    final user = body['user'];

    if (user is! Map<String, dynamic>) {
      throw ApiException('Respons profil dari server tidak lengkap.');
    }

    return user;
  }

  /// Mengunggah foto profil pengguna. Mengembalikan URL publik foto baru.
  static Future<String?> uploadAvatar({
    required String token,
    required String filePath,
    required String fileName,
    required MediaType contentType,
    http.Client? client,
  }) async {
    final body = await _sendMultipart(
      path: '/users/avatar',
      token: token,
      field: 'avatar',
      filePath: filePath,
      fileName: fileName,
      contentType: contentType,
      client: client,
    );
    return body['avatarUrl']?.toString();
  }

  /// Menghapus foto profil pengguna.
  static Future<void> removeAvatar({
    required String token,
    http.Client? client,
  }) async {
    await _request(
      '/users/avatar',
      method: 'DELETE',
      token: token,
      client: client,
    );
  }

  /// Mengambil pengajuan skripsi milik mahasiswa yang sedang login.
  /// Mengembalikan `null` bila belum ada pengajuan.
  static Future<Skripsi?> getMySkripsi({
    required String token,
    http.Client? client,
  }) async {
    final body = await _request('/skripsi/saya', token: token, client: client);
    final data = body['data'];

    if (data == null) return null;

    if (data is! Map<String, dynamic>) {
      throw ApiException('Format data pengajuan tidak dikenali.');
    }

    return Skripsi.fromJson(data);
  }

  // ---------------------------------------------------------------------------
  // Dashboard & pemetaan
  // ---------------------------------------------------------------------------

  static Future<DashboardData> getDashboard({
    required String token,
    http.Client? client,
  }) async {
    final body = await _request('/dashboard', token: token, client: client);
    return DashboardData.fromJson(body);
  }

  static Future<PemetaanData> getPemetaan({
    String? token,
    http.Client? client,
  }) async {
    final body = await _request('/pemetaan', token: token, client: client);
    return PemetaanData.fromJson(body);
  }

  // ---------------------------------------------------------------------------
  // Skripsi
  // ---------------------------------------------------------------------------

  static Future<List<Skripsi>> getSkripsiList({
    required String token,
    String? search,
    int? tahun,
    String? programStudi,
    String? peminatan,
    http.Client? client,
  }) async {
    final query = <String, String>{
      if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
      if (tahun != null && tahun > 0) 'tahun': tahun.toString(),
      if (programStudi != null && programStudi.trim().isNotEmpty)
        'programStudi': programStudi.trim(),
      if (peminatan != null && peminatan.trim().isNotEmpty)
        'peminatan': peminatan.trim(),
    };
    final body = await _request(
      '/skripsi',
      token: token,
      query: query,
      client: client,
    );
    return _bacaDaftarSkripsi(body);
  }

  static Future<Skripsi> getSkripsiById({
    required int id,
    required String token,
    http.Client? client,
  }) async {
    final body = await _request('/skripsi/$id', token: token, client: client);
    final data = body['data'];
    if (data is! Map<String, dynamic>) {
      throw ApiException('Format detail skripsi tidak dikenali.');
    }
    return Skripsi.fromJson(data);
  }

  static Future<int> createSkripsi({
    required String token,
    required String judul,
    String? abstrak,
    required int tahun,
    http.Client? client,
  }) async {
    final body = await _request(
      '/skripsi',
      method: 'POST',
      token: token,
      jsonBody: {
        'judul': judul.trim(),
        if (abstrak != null && abstrak.trim().isNotEmpty)
          'abstrak': abstrak.trim(),
        'tahun': tahun,
      },
      client: client,
    );
    final id = body['id'];
    if (id is! num || id.toInt() <= 0) {
      throw ApiException('Server tidak mengembalikan ID pengajuan.');
    }
    return id.toInt();
  }

  static Future<void> updateSkripsi({
    required int id,
    required String token,
    String? judul,
    String? abstrak,
    int? tahun,
    http.Client? client,
  }) async {
    await _request(
      '/skripsi/$id',
      method: 'PUT',
      token: token,
      jsonBody: {
        if (judul != null) 'judul': judul.trim(),
        if (abstrak != null)
          'abstrak': abstrak.trim().isEmpty ? null : abstrak.trim(),
        'tahun': ?tahun,
      },
      client: client,
    );
  }

  static Future<void> reviseSkripsi({
    required int id,
    required String token,
    String? judul,
    String? abstrak,
    int? tahun,
    http.Client? client,
  }) async {
    await _request(
      '/skripsi/$id/revisi',
      method: 'PATCH',
      token: token,
      jsonBody: {
        if (judul != null) 'judul': judul.trim(),
        if (abstrak != null)
          'abstrak': abstrak.trim().isEmpty ? null : abstrak.trim(),
        'tahun': ?tahun,
      },
      client: client,
    );
  }

  static Future<void> submitSkripsi({
    required int id,
    required String token,
    http.Client? client,
  }) async {
    await _request(
      '/skripsi/$id/submit',
      method: 'PATCH',
      token: token,
      jsonBody: const {},
      client: client,
    );
  }

  static Future<void> deleteSkripsi({
    required int id,
    required String token,
    http.Client? client,
  }) async {
    await _request(
      '/skripsi/$id',
      method: 'DELETE',
      token: token,
      client: client,
    );
  }

  /// Mengunggah PDF skripsi. [onProgress] bernilai 0.0 sampai 1.0.
  /// Mengembalikan `fileUrl` dari server bila tersedia.
  static Future<String?> uploadSkripsiPdf({
    required int id,
    required String token,
    required String filePath,
    required String fileName,
    ValueChanged<double>? onProgress,
    http.Client? client,
  }) async {
    final body = await _sendMultipart(
      path: '/skripsi/$id/upload',
      token: token,
      field: 'file',
      filePath: filePath,
      fileName: fileName,
      contentType: MediaType('application', 'pdf'),
      onProgress: onProgress,
      client: client,
    );
    return body['fileUrl']?.toString();
  }

  /// Mengunggah sampul skripsi (JPG, PNG, atau WEBP maksimal 2 MB).
  static Future<String?> uploadSkripsiCover({
    required int id,
    required String token,
    required String filePath,
    required String fileName,
    required MediaType contentType,
    ValueChanged<double>? onProgress,
    http.Client? client,
  }) async {
    final body = await _sendMultipart(
      path: '/skripsi/$id/cover',
      token: token,
      field: 'cover',
      filePath: filePath,
      fileName: fileName,
      contentType: contentType,
      onProgress: onProgress,
      client: client,
    );
    return body['coverUrl']?.toString();
  }

  static Future<void> removeSkripsiCover({
    required int id,
    required String token,
    http.Client? client,
  }) async {
    await _request(
      '/skripsi/$id/cover',
      method: 'DELETE',
      token: token,
      client: client,
    );
  }

  /// Mengunduh PDF dengan progres byte. Bila token tersedia, endpoint
  /// internal `/:id/file` dipakai agar draft dan pengajuan tetap terlindungi.
  /// Tanpa token, hanya URL publik skripsi yang disetujui yang boleh dipakai.
  static Future<Uint8List> downloadSkripsiPdf({
    required int id,
    required String? token,
    String? publicUrl,
    ValueChanged<double>? onProgress,
    http.Client? client,
  }) async {
    final memakaiToken = token != null && token.trim().isNotEmpty;
    final publicUri = (publicUrl == null || publicUrl.trim().isEmpty)
        ? null
        : Uri.tryParse(assetUrl(publicUrl));

    final uri = memakaiToken ? _buatUri('/skripsi/$id/file') : publicUri;

    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      throw ApiException('Alamat berkas PDF tidak tersedia.');
    }

    final httpClient = client ?? http.Client();
    final label = 'GET ${uri.origin}${uri.path}';
    final request = http.Request('GET', uri);
    request.headers['Accept'] = 'application/pdf';
    if (memakaiToken) {
      request.headers['Authorization'] = 'Bearer ${token.trim()}';
    }

    try {
      if (kDebugMode) debugPrint('[API] $label');

      final response = await httpClient.send(request).timeout(_uploadTimeout);
      if (kDebugMode) {
        debugPrint('[API] $label -> HTTP ${response.statusCode}');
      }

      if (response.statusCode == 401) {
        throw UnauthorizedException(
          await _pesanDariStream(response) ??
              'Sesi kamu sudah berakhir. Silakan masuk kembali.',
        );
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException(
          await _pesanDariStream(response) ??
              'Berkas tidak dapat diunduh (HTTP ${response.statusCode}).',
        );
      }

      final total = response.contentLength ?? 0;
      final potongan = <List<int>>[];
      var diterima = 0;

      await for (final chunk in response.stream) {
        potongan.add(chunk);
        diterima += chunk.length;
        if (total > 0) {
          onProgress?.call((diterima / total).clamp(0.0, 1.0));
        }
      }

      if (diterima == 0) {
        throw ApiException('Berkas PDF dari server kosong.');
      }

      onProgress?.call(1);

      final bytes = Uint8List(diterima);
      var offset = 0;
      for (final chunk in potongan) {
        bytes.setRange(offset, offset + chunk.length, chunk);
        offset += chunk.length;
      }

      return bytes;
    } on ApiException {
      rethrow;
    } catch (error) {
      _catatErrorTransport(label, error, token: token);
      throw ApiException(pesanRamah(error));
    } finally {
      if (client == null) httpClient.close();
    }
  }

  /// Mengunduh PDF internal (draft/pengajuan) memakai token.
  static Future<Uint8List> downloadSkripsiFile({
    required int id,
    required String token,
    http.Client? client,
  }) async {
    final uri = _buatUri('/skripsi/$id/file');
    final httpClient = client ?? http.Client();
    final label = 'GET ${uri.origin}${uri.path}';

    try {
      if (kDebugMode) debugPrint('[API] $label');
      final response = await httpClient
          .get(
            uri,
            headers: {
              'Accept': 'application/pdf',
              if (token.isNotEmpty) 'Authorization': 'Bearer $token',
            },
          )
          .timeout(_timeout);

      if (kDebugMode) debugPrint('[API] $label -> HTTP ${response.statusCode}');

      if (response.statusCode == 401) {
        throw UnauthorizedException(
          _pesanDariBody(response) ??
              'Sesi kamu sudah berakhir. Silakan masuk kembali.',
        );
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException(
          _pesanDariBody(response) ??
              'Berkas tidak dapat diunduh (HTTP ${response.statusCode}).',
        );
      }

      if (response.bodyBytes.isEmpty) {
        throw ApiException('Berkas PDF dari server kosong.');
      }

      return response.bodyBytes;
    } on ApiException {
      rethrow;
    } catch (error) {
      _catatErrorTransport(label, error, token: token);
      throw ApiException(pesanRamah(error));
    } finally {
      if (client == null) httpClient.close();
    }
  }

  // ---------------------------------------------------------------------------
  // Peminatan mahasiswa
  // ---------------------------------------------------------------------------

  static Future<PeminatanSaya> getPeminatanSaya({
    required String token,
    http.Client? client,
  }) async {
    final body = await _request(
      '/peminatan/saya',
      token: token,
      client: client,
    );
    final data = body['data'];
    if (data is! Map<String, dynamic>) {
      throw ApiException('Format data peminatan tidak dikenali.');
    }
    return PeminatanSaya.fromJson(data);
  }

  static Future<void> pilihPeminatan({
    required String token,
    required String peminatan,
    http.Client? client,
  }) async {
    await _request(
      '/peminatan/peminatan',
      method: 'PATCH',
      token: token,
      jsonBody: {'peminatan': peminatan},
      client: client,
    );
  }

  // ---------------------------------------------------------------------------
  // Persetujuan Kaprodi
  // ---------------------------------------------------------------------------

  static Future<List<Skripsi>> getPendingApprovals({
    required String token,
    http.Client? client,
  }) async {
    final body = await _request('/persetujuan', token: token, client: client);
    return _bacaDaftarSkripsi(body);
  }

  static Future<void> approveSkripsi({
    required int id,
    required String token,
    http.Client? client,
  }) async {
    await _request(
      '/persetujuan/$id/approve',
      method: 'PATCH',
      token: token,
      jsonBody: const {},
      client: client,
    );
  }

  static Future<void> rejectSkripsi({
    required int id,
    required String token,
    String? alasan,
    http.Client? client,
  }) async {
    final trimmed = alasan?.trim();
    await _request(
      '/persetujuan/$id/reject',
      method: 'PATCH',
      token: token,
      jsonBody: {if (trimmed != null && trimmed.isNotEmpty) 'alasan': trimmed},
      client: client,
    );
  }

  // ---------------------------------------------------------------------------
  // Tendik: data mahasiswa & verifikasi registrasi
  // ---------------------------------------------------------------------------

  static Future<List<MahasiswaData>> getMahasiswaList({
    required String token,
    http.Client? client,
  }) async {
    final body = await _request('/mahasiswa', token: token, client: client);
    return jsonMapList(body['data']).map(MahasiswaData.fromJson).toList();
  }

  static Future<void> createMahasiswa({
    required String token,
    required String email,
    required String nim,
    required String programStudi,
    http.Client? client,
  }) async {
    await _request(
      '/mahasiswa',
      method: 'POST',
      token: token,
      jsonBody: {
        'email': email.trim().toLowerCase(),
        'nim': nim.trim(),
        'programStudi': programStudi.trim(),
      },
      client: client,
    );
  }

  static Future<void> updateMahasiswa({
    required int id,
    required String token,
    required String nama,
    required String email,
    required String nim,
    required String programStudi,
    String? peminatan,
    http.Client? client,
  }) async {
    await _request(
      '/mahasiswa/$id',
      method: 'PUT',
      token: token,
      jsonBody: {
        'nama': nama.trim(),
        'email': email.trim().toLowerCase(),
        'nim': nim.trim(),
        'programStudi': programStudi.trim(),
        'peminatan': peminatan?.trim().isEmpty == true ? null : peminatan,
      },
      client: client,
    );
  }

  static Future<void> deleteMahasiswa({
    required int id,
    required String token,
    http.Client? client,
  }) async {
    await _request(
      '/mahasiswa/$id',
      method: 'DELETE',
      token: token,
      client: client,
    );
  }

  static Future<VerificationQueuePage> getVerificationQueue({
    required String token,
    String? kategori,
    String? status,
    String? q,
    int page = 1,
    int limit = 20,
    http.Client? client,
  }) async {
    final query = <String, String>{
      if (kategori != null && kategori.isNotEmpty) 'kategori': kategori,
      if (status != null && status.isNotEmpty) 'status': status,
      if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
      'page': page.toString(),
      'limit': limit.toString(),
    };
    final body = await _request(
      '/tendik/antrean-verifikasi',
      token: token,
      query: query,
      client: client,
    );
    return VerificationQueuePage.fromJson(body);
  }

  static Future<RegistrationPage> getRegistrations({
    required String token,
    String? status,
    String? q,
    int page = 1,
    int limit = 20,
    http.Client? client,
  }) async {
    final query = <String, String>{
      if (status != null && status.isNotEmpty) 'status': status,
      if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
      'page': page.toString(),
      'limit': limit.toString(),
    };
    final body = await _request(
      '/tendik/registrasi',
      token: token,
      query: query,
      client: client,
    );
    return RegistrationPage.fromJson(body);
  }

  static Future<void> approveRegistration({
    required int id,
    required String token,
    required String nim,
    required String programStudi,
    http.Client? client,
  }) async {
    await _request(
      '/tendik/registrasi/$id/setujui',
      method: 'POST',
      token: token,
      jsonBody: {'nim': nim.trim(), 'programStudi': programStudi.trim()},
      client: client,
    );
  }

  static Future<void> rejectRegistration({
    required int id,
    required String token,
    required String alasan,
    http.Client? client,
  }) async {
    await _request(
      '/tendik/registrasi/$id/tolak',
      method: 'POST',
      token: token,
      jsonBody: {'alasan': alasan.trim()},
      client: client,
    );
  }

  static Future<SimatLinkPage> getSimatLinkRequests({
    required String token,
    String? status,
    String? q,
    int page = 1,
    int limit = 20,
    http.Client? client,
  }) async {
    final query = <String, String>{
      if (status != null && status.isNotEmpty) 'status': status,
      if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
      'page': page.toString(),
      'limit': limit.toString(),
    };
    final body = await _request(
      '/tendik/tautan-simat',
      token: token,
      query: query,
      client: client,
    );
    return SimatLinkPage.fromJson(body);
  }

  static Future<void> approveSimatLinkRequest({
    required int id,
    required String token,
    http.Client? client,
  }) async {
    await _request(
      '/tendik/tautan-simat/$id/setujui',
      method: 'POST',
      token: token,
      jsonBody: const {},
      client: client,
    );
  }

  static Future<void> rejectSimatLinkRequest({
    required int id,
    required String token,
    required String alasan,
    http.Client? client,
  }) async {
    await _request(
      '/tendik/tautan-simat/$id/tolak',
      method: 'POST',
      token: token,
      jsonBody: {'alasan': alasan.trim()},
      client: client,
    );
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
      if (!kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android &&
          serverUrl == 'http://127.0.0.1:3000') {
        return 'Backend tidak terjangkau lewat USB. Periksa kabel dan izin USB '
            'debugging, lalu jalankan kembali run-mobile.cmd -Target android.';
      }
      return 'Tidak dapat terhubung ke server. Pastikan backend sudah berjalan '
          'dan alamat API sudah benar.';
    }

    if (teks.contains('FormatException')) {
      return 'Respons dari server tidak dapat dibaca.';
    }

    return 'Terjadi kesalahan saat menghubungi server. Silakan coba lagi.';
  }

  // ---------------------------------------------------------------------------
  // Internal
  // ---------------------------------------------------------------------------

  static List<Skripsi> _bacaDaftarSkripsi(Map<String, dynamic> body) {
    final data = body['data'];

    if (data is! List) {
      throw ApiException('Format data skripsi dari server tidak dikenali.');
    }

    return data
        .whereType<Map<String, dynamic>>()
        .map(Skripsi.fromJson)
        .toList();
  }

  static Uri _buatUri(String path, {Map<String, String>? query}) {
    var uri = Uri.tryParse('$baseUrl$path');
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      throw ApiException('API_BASE_URL harus berupa alamat HTTP atau HTTPS.');
    }
    if (query != null && query.isNotEmpty) {
      uri = uri.replace(queryParameters: {...uri.queryParameters, ...query});
    }
    return uri;
  }

  static Future<Map<String, dynamic>> _request(
    String path, {
    String? method,
    String? token,
    Map<String, String>? query,
    Map<String, dynamic>? jsonBody,
    http.Client? client,
    Set<int>? rawStatuses,
  }) async {
    final uri = _buatUri(path, query: query);
    final httpClient = client ?? http.Client();
    // Body JSON selalu berarti POST kecuali pemanggil memilih verb lain
    // (PUT/PATCH). Ini mencegah request berisi body tidak sengaja terkirim
    // sebagai GET dan berakhir "Endpoint tidak ditemukan".
    final verb = (method ?? (jsonBody != null ? 'POST' : 'GET')).toUpperCase();
    final hasBody = jsonBody != null;
    // origin + path tidak mengandung userInfo, query, atau fragmen.
    final label = '$verb ${uri.origin}${uri.path}';
    final headers = {
      'Accept': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      if (hasBody) 'Content-Type': 'application/json',
    };

    try {
      if (kDebugMode) debugPrint('[API] $label');

      late Future<http.Response> request;
      switch (verb) {
        case 'POST':
          request = httpClient.post(
            uri,
            headers: headers,
            body: jsonEncode(jsonBody ?? const {}),
          );
          break;
        case 'PUT':
          request = httpClient.put(
            uri,
            headers: headers,
            body: jsonEncode(jsonBody ?? const {}),
          );
          break;
        case 'PATCH':
          request = httpClient.patch(
            uri,
            headers: headers,
            body: jsonEncode(jsonBody ?? const {}),
          );
          break;
        case 'DELETE':
          request = httpClient.delete(uri, headers: headers);
          break;
        default:
          request = httpClient.get(uri, headers: headers);
      }

      final response = await request.timeout(_timeout);
      if (kDebugMode) debugPrint('[API] $label -> HTTP ${response.statusCode}');

      // Beberapa alur (mis. login SIMAT) perlu membaca body pada status
      // non-2xx tanpa diperlakukan sebagai kegagalan transport.
      if (rawStatuses != null && rawStatuses.contains(response.statusCode)) {
        return _decodeBody(response);
      }

      return _handleResponse(response);
    } on ApiException {
      // Pesan dari backend dapat berisi data pengguna; status sudah dicatat.
      rethrow;
    } catch (error) {
      _catatErrorTransport(label, error, token: token, jsonBody: jsonBody);
      throw ApiException(pesanRamah(error));
    } finally {
      if (client == null) httpClient.close();
    }
  }

  static Future<Map<String, dynamic>> _sendMultipart({
    required String path,
    required String token,
    required String field,
    required String filePath,
    required String fileName,
    required MediaType contentType,
    ValueChanged<double>? onProgress,
    http.Client? client,
  }) async {
    final uri = _buatUri(path);
    final httpClient = client ?? http.Client();
    final label = 'POST ${uri.origin}${uri.path}';

    try {
      final request = _ProgressMultipartRequest(
        'POST',
        uri,
        onProgress: onProgress,
      );
      request.headers['Accept'] = 'application/json';
      if (token.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $token';
      }
      request.files.add(
        await http.MultipartFile.fromPath(
          field,
          filePath,
          filename: fileName,
          contentType: contentType,
        ),
      );

      if (kDebugMode) debugPrint('[API] $label');

      final streamed = await httpClient.send(request).timeout(_uploadTimeout);
      final response = await http.Response.fromStream(streamed);

      if (kDebugMode) debugPrint('[API] $label -> HTTP ${response.statusCode}');

      return _handleResponse(response);
    } on ApiException {
      rethrow;
    } catch (error) {
      if (error.toString().contains('FileSystemException')) {
        throw ApiException('Berkas tidak dapat dibaca dari perangkat.');
      }
      _catatErrorTransport(label, error, token: token);
      throw ApiException(pesanRamah(error));
    } finally {
      if (client == null) httpClient.close();
    }
  }

  static void _catatErrorTransport(
    String label,
    Object error, {
    String? token,
    Map<String, dynamic>? jsonBody,
  }) {
    if (!kDebugMode) return;

    // Pada Android, toString() ClientException menyertakan errno socket.
    // Jangan cetak source FormatException, header, atau body login.
    var detail = switch (error) {
      http.ClientException e => e.toString(),
      TimeoutException e => 'batas waktu ${e.duration?.inSeconds} detik',
      FormatException e => e.message,
      _ => '',
    };
    for (final secret in [
      token,
      jsonBody?['password']?.toString(),
      jsonBody?['email']?.toString(),
    ]) {
      if (secret != null && secret.isNotEmpty) {
        detail = detail.replaceAll(secret, '[disamarkan]');
      }
    }
    debugPrint('[API] $label -> ${error.runtimeType}: $detail');
  }

  static Map<String, dynamic> _decodeBody(http.Response response) {
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {
      // Bukan JSON (mis. halaman HTML dari proxy): gunakan objek kosong.
    }
    return <String, dynamic>{};
  }

  static Map<String, dynamic> _handleResponse(http.Response response) {
    Map<String, dynamic> body;
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Objek JSON diperlukan.');
      }
      body = decoded;
    } on FormatException {
      // Misalnya proxy mengembalikan halaman HTML 502: pertahankan statusnya.
      if (response.statusCode >= 200 && response.statusCode < 300) rethrow;
      body = {};
    }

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

  static Future<String?> _pesanDariStream(
    http.StreamedResponse response,
  ) async {
    try {
      final text = await response.stream.bytesToString();
      final decoded = jsonDecode(text);
      if (decoded is Map<String, dynamic>) {
        final message = decoded['message']?.toString().trim();
        if (message != null && message.isNotEmpty) return message;
      }
    } catch (_) {
      // Bukan JSON: gunakan pesan umum di pemanggil.
    }
    return null;
  }

  static String? _pesanDariBody(http.Response response) {
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map<String, dynamic>) {
        final message = decoded['message']?.toString().trim();
        if (message != null && message.isNotEmpty) return message;
      }
    } catch (_) {
      // Bukan JSON: gunakan pesan umum di pemanggil.
    }
    return null;
  }
}

/// Multipart request yang melaporkan progres byte yang sudah dikirim.
class _ProgressMultipartRequest extends http.MultipartRequest {
  _ProgressMultipartRequest(super.method, super.url, {this.onProgress});

  final ValueChanged<double>? onProgress;

  @override
  http.ByteStream finalize() {
    final total = contentLength;
    var sent = 0;

    final stream = super.finalize().transform(
      StreamTransformer<List<int>, List<int>>.fromHandlers(
        handleData: (data, sink) {
          sent += data.length;
          if (total > 0) {
            final value = (sent / total).clamp(0.0, 1.0);
            onProgress?.call(value);
          }
          sink.add(data);
        },
      ),
    );

    return http.ByteStream(stream);
  }
}

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Menyimpan sesi login (token + profil) agar tetap aktif setelah aplikasi
/// ditutup.
///
/// JWT Repository disimpan di penyimpanan aman perangkat
/// (`flutter_secure_storage`). Profil non-rahasia disimpan di
/// `SharedPreferences` agar dapat dipulihkan saat offline. Password dan token
/// SIMAT tidak pernah disimpan: SIMAT hanya ditukar dengan JWT Repository di
/// backend.
class AuthService extends ChangeNotifier {
  AuthService._();

  static final AuthService instance = AuthService._();

  static const String _tokenKey = 'auth.token';
  static const String _userKey = 'auth.user';
  static const String _localProfilePrefix = 'auth.localProfile.';
  static const String _secureTokenKey = 'repository.jwt';

  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage(
    aOptions: AndroidOptions(),
  );

  String? _token;
  Map<String, dynamic>? _user;

  String? get token => _token;
  Map<String, dynamic>? get user => _user;
  bool get isLoggedIn => _token != null && _user != null;
  String get role => (_user?['role'] ?? '').toString();
  String get nama => (_user?['nama'] ?? '').toString();
  String get email => (_user?['email'] ?? '').toString();
  String get avatarUrl => (_user?['avatarUrl'] ?? '').toString();
  String get telepon => (_user?['telepon'] ?? '').toString();
  String get bio => (_user?['bio'] ?? '').toString();

  // Identitas akademik hasil verifikasi SIMAT (kosong untuk akun lokal).
  String get nim => (_user?['nim'] ?? '').toString();
  String get programStudi => (_user?['programStudi'] ?? '').toString();
  String get angkatan => (_user?['angkatan'] ?? '').toString();
  String get statusAkademik => (_user?['statusAkademik'] ?? '').toString();
  String get accountEmail => (_user?['accountEmail'] ?? '').toString();
  String get authProvider => (_user?['authProvider'] ?? 'local').toString();
  String get simatMode => (_user?['simatMode'] ?? '').toString();
  bool get simatVerified => _user?['simatVerified'] == true;

  /// True bila sesi berasal dari SIMAT dan identitasnya sudah terverifikasi.
  bool get isSimat => authProvider == 'simat' && simatVerified;

  /// Nama, NIM, dan program studi milik identitas SIMAT tidak boleh diubah
  /// lewat overlay profil lokal.
  bool get identityLocked => _user?['identityLocked'] == true || isSimat;

  /// Kunci penyimpanan profil lokal. Profil nama/telepon/bio hanya tersimpan
  /// di perangkat (tidak ada endpoint server), sama seperti perilaku web.
  String get _localProfileKey {
    final id = (_user?['id'] ?? '').toString();
    final email = (_user?['email'] ?? '').toString();
    return '$_localProfilePrefix${id.isNotEmpty ? id : email}';
  }

  Map<String, dynamic> _applyLocalProfile(
    Map<String, dynamic> user,
    Map<String, dynamic>? local,
  ) {
    if (local == null || local.isEmpty) return user;

    final lockNama =
        user['identityLocked'] == true ||
        (user['authProvider'] == 'simat' && user['simatVerified'] == true);
    final hasil = Map<String, dynamic>.from(user);
    for (final key in const ['nama', 'telepon', 'bio']) {
      // Nama SIMAT adalah identitas terverifikasi. Jangan pernah ditimpa
      // profil lokal lama yang mungkin masih tersimpan di perangkat.
      if (key == 'nama' && lockNama) continue;
      final value = local[key];
      if (value is String && value.isNotEmpty) hasil[key] = value;
    }
    return hasil;
  }

  /// Membaca JWT dari penyimpanan aman, lalu memigrasikan token lama yang
  /// sebelumnya tersimpan di `SharedPreferences`.
  Future<String?> _bacaToken() async {
    try {
      final value = await _secureStorage.read(key: _secureTokenKey);
      if (value != null && value.isNotEmpty) return value;
    } catch (_) {
      // Plugin tidak tersedia (mis. unit test): coba token lama di bawah.
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final legacy = prefs.getString(_tokenKey);
      if (legacy != null && legacy.isNotEmpty) {
        final aman = await _tulisToken(legacy);
        if (aman) await prefs.remove(_tokenKey);
        return legacy;
      }
    } catch (_) {
      // abaikan
    }

    return null;
  }

  /// Menyimpan JWT ke penyimpanan aman. Bila plugin tidak tersedia, token
  /// disimpan di memori dan `SharedPreferences` hanya sebagai jalur cadangan
  /// untuk pengujian. Tidak ada password/token SIMAT yang melewati fungsi ini.
  Future<bool> _tulisToken(String token) async {
    try {
      await _secureStorage.write(key: _secureTokenKey, value: token);
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(_tokenKey);
      } catch (_) {
        // abaikan
      }
      return true;
    } catch (_) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_tokenKey, token);
      } catch (_) {
        // Sesi tetap aktif di memori walau penyimpanan gagal.
      }
      return false;
    }
  }

  Future<void> _hapusToken() async {
    try {
      await _secureStorage.delete(key: _secureTokenKey);
    } catch (_) {
      // abaikan
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_tokenKey);
    } catch (_) {
      // abaikan
    }
  }

  /// Memulihkan sesi tersimpan. Dipanggil sekali saat aplikasi start.
  Future<void> load() async {
    try {
      final token = await _bacaToken();
      final prefs = await SharedPreferences.getInstance();
      final rawUser = prefs.getString(_userKey);

      Map<String, dynamic>? user;
      if (rawUser != null && rawUser.isNotEmpty) {
        final decoded = jsonDecode(rawUser);
        if (decoded is Map<String, dynamic>) user = decoded;
      }

      if (token == null || token.isEmpty || user == null) {
        _token = null;
        _user = null;
      } else {
        final id = (user['id'] ?? '').toString();
        final email = (user['email'] ?? '').toString();
        final key = '$_localProfilePrefix${id.isNotEmpty ? id : email}';
        final rawLocal = prefs.getString(key);
        Map<String, dynamic>? local;
        if (rawLocal != null && rawLocal.isNotEmpty) {
          final decoded = jsonDecode(rawLocal);
          if (decoded is Map<String, dynamic>) local = decoded;
        }
        _token = token;
        _user = _applyLocalProfile(user, local);
      }
    } catch (_) {
      _token = null;
      _user = null;
    }

    notifyListeners();
  }

  /// Menyimpan sesi setelah login berhasil.
  ///
  /// [user] adalah profil dari respons Repository (`/auth/login` atau
  /// `/auth/simat/login`). Tidak boleh berisi password atau token SIMAT.
  Future<void> save({
    required String token,
    required Map<String, dynamic> user,
  }) async {
    _user = user;
    _token = token;
    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();
      final id = (user['id'] ?? '').toString();
      final email = (user['email'] ?? '').toString();
      final key = '$_localProfilePrefix${id.isNotEmpty ? id : email}';
      final rawLocal = prefs.getString(key);
      Map<String, dynamic>? local;
      if (rawLocal != null && rawLocal.isNotEmpty) {
        final decoded = jsonDecode(rawLocal);
        if (decoded is Map<String, dynamic>) local = decoded;
      }

      _user = _applyLocalProfile(user, local);
      await _tulisToken(token);
      await prefs.setString(_userKey, jsonEncode(_user));
      notifyListeners();
    } catch (_) {
      // Sesi tetap aktif di memori walau penyimpanan gagal.
    }
  }

  /// Memperbarui profil (mis. setelah memanggil `/auth/me`). Profil lokal
  /// (nama/telepon/bio) tetap dipertahankan di atas respons server.
  Future<void> updateUser(Map<String, dynamic> user) async {
    final merged = Map<String, dynamic>.from(user);
    // `/auth/me` tidak memuat mode SIMAT. Pertahankan petunjuk mode dari sesi
    // tersimpan agar badge "Terverifikasi" vs "Mode Simulasi" tidak berubah.
    if (merged['simatMode'] == null &&
        _user?['simatMode'] != null &&
        merged['authProvider'] == 'simat') {
      merged['simatMode'] = _user!['simatMode'];
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final id = (merged['id'] ?? '').toString();
      final email = (merged['email'] ?? '').toString();
      final key = '$_localProfilePrefix${id.isNotEmpty ? id : email}';
      final rawLocal = prefs.getString(key);
      Map<String, dynamic>? local;
      if (rawLocal != null && rawLocal.isNotEmpty) {
        final decoded = jsonDecode(rawLocal);
        if (decoded is Map<String, dynamic>) local = decoded;
      }
      _user = _applyLocalProfile(merged, local);
      await prefs.setString(_userKey, jsonEncode(_user));
    } catch (_) {
      _user = merged;
    }

    notifyListeners();
  }

  /// Menyimpan profil lokal (nama, telepon, bio) hanya di perangkat ini.
  ///
  /// Untuk sesi SIMAT, nama tidak disimpan sebagai overlay karena identitas
  /// resmi mengikuti SIMAT.
  Future<void> updateLocalProfile({
    required String nama,
    required String telepon,
    required String bio,
  }) async {
    final current = _user;
    if (current == null) return;

    final local = <String, dynamic>{
      if (!identityLocked) 'nama': nama.trim(),
      'telepon': telepon.trim(),
      'bio': bio.trim(),
    };
    _user = _applyLocalProfile(current, local);
    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_localProfileKey, jsonEncode(local));
      await prefs.setString(_userKey, jsonEncode(_user));
    } catch (_) {
      // Perubahan tetap aktif di memori walau penyimpanan gagal.
    }
  }

  /// Menghapus sesi (logout).
  Future<void> logout() async {
    _token = null;
    _user = null;
    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_userKey);
    } catch (_) {
      // abaikan
    }
    await _hapusToken();
  }
}

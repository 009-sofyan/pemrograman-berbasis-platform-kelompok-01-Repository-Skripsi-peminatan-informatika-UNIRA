import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Menyimpan sesi login (token + profil) agar tetap aktif setelah aplikasi
/// ditutup.
///
/// Token disimpan di `SharedPreferences` (tidak terenkripsi). Untuk kebutuhan
/// produksi, pertimbangkan `flutter_secure_storage`.
class AuthService extends ChangeNotifier {
  AuthService._();

  static final AuthService instance = AuthService._();

  static const String _tokenKey = 'auth.token';
  static const String _userKey = 'auth.user';
  static const String _localProfilePrefix = 'auth.localProfile.';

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

    final hasil = Map<String, dynamic>.from(user);
    for (final key in const ['nama', 'telepon', 'bio']) {
      final value = local[key];
      if (value is String && value.isNotEmpty) hasil[key] = value;
    }
    return hasil;
  }

  /// Memulihkan sesi tersimpan. Dipanggil sekali saat aplikasi start.
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString(_tokenKey);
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
  Future<void> save({
    required String token,
    required Map<String, dynamic> user,
  }) async {
    _user = user;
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
      _token = token;
      await prefs.setString(_tokenKey, token);
      await prefs.setString(_userKey, jsonEncode(_user));
      notifyListeners();
    } catch (_) {
      // Sesi tetap aktif di memori walau penyimpanan gagal.
    }
  }

  /// Memperbarui profil (mis. setelah memanggil `/auth/me`). Profil lokal
  /// (nama/telepon/bio) tetap dipertahankan di atas respons server.
  Future<void> updateUser(Map<String, dynamic> user) async {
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
      await prefs.setString(_userKey, jsonEncode(_user));
    } catch (_) {
      _user = user;
    }

    notifyListeners();
  }

  /// Menyimpan profil lokal (nama, telepon, bio) hanya di perangkat ini.
  Future<void> updateLocalProfile({
    required String nama,
    required String telepon,
    required String bio,
  }) async {
    final current = _user;
    if (current == null) return;

    final local = <String, dynamic>{
      'nama': nama.trim(),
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
      await prefs.remove(_tokenKey);
      await prefs.remove(_userKey);
    } catch (_) {
      // abaikan
    }
  }
}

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

  String? _token;
  Map<String, dynamic>? _user;

  String? get token => _token;
  Map<String, dynamic>? get user => _user;
  bool get isLoggedIn => _token != null && _user != null;
  String get role => (_user?['role'] ?? '').toString();
  String get nama => (_user?['nama'] ?? '').toString();
  String get email => (_user?['email'] ?? '').toString();
  String get avatarUrl => (_user?['avatarUrl'] ?? '').toString();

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
        _token = token;
        _user = user;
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
    _token = token;
    _user = user;
    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_tokenKey, token);
      await prefs.setString(_userKey, jsonEncode(user));
    } catch (_) {
      // Sesi tetap aktif di memori walau penyimpanan gagal.
    }
  }

  /// Memperbarui profil (mis. setelah memanggil `/auth/me`).
  Future<void> updateUser(Map<String, dynamic> user) async {
    _user = user;
    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_userKey, jsonEncode(user));
    } catch (_) {
      // abaikan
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

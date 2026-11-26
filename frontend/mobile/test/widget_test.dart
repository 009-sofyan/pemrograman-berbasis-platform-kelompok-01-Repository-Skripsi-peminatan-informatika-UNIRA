import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mobile/main.dart';
import 'package:mobile/models/skripsi.dart';
import 'package:mobile/services/api_service.dart';
import 'package:mobile/services/auth_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Skripsi.fromJson', () {
    test('membaca data lengkap dari API', () {
      final skripsi = Skripsi.fromJson({
        'id': 1,
        'judul': 'Judul Skripsi',
        'abstrak': 'Abstrak penelitian.',
        'tahun': 2026,
        'status': 'disetujui',
        'programStudi': 'Informatika',
        'peminatan': 'Smart Agriculture',
        'namaMahasiswa': 'Nama Mahasiswa',
        'coverUrl': '/uploads/covers/a.jpg',
        'fileUrl': '/api/skripsi/1/download',
        'createdAt': '2026-11-18T12:30:50.000Z',
      });

      expect(skripsi.id, 1);
      expect(skripsi.judul, 'Judul Skripsi');
      expect(skripsi.tahun, 2026);
      expect(skripsi.status, 'disetujui');
      expect(skripsi.coverUrl, '/uploads/covers/a.jpg');
      expect(skripsi.fileUrl, '/api/skripsi/1/download');
      expect(skripsi.createdAt, isNotNull);
    });

    test('tetap aman saat field kosong atau bertipe lain', () {
      final skripsi = Skripsi.fromJson({
        'id': '2',
        'tahun': '2025',
        'coverUrl': '   ',
      });

      expect(skripsi.id, 2);
      expect(skripsi.tahun, 2025);
      expect(skripsi.judul, '');
      expect(skripsi.abstrak, '');
      expect(skripsi.coverUrl, isNull);
      expect(skripsi.fileUrl, isNull);
      expect(skripsi.createdAt, isNull);
    });

    test('membaca data pengajuan mahasiswa', () {
      final skripsi = Skripsi.fromJson({
        'id': 9,
        'judul': 'Judul Pengajuan',
        'status': 'ditolak',
        'rejectReason': 'Abstrak terlalu singkat.',
        'reviewerName': 'Kaprodi',
        'submittedAt': '2026-11-20T08:00:00.000Z',
        'nim': '2024520053',
      });

      expect(skripsi.status, 'ditolak');
      expect(skripsi.rejectReason, 'Abstrak terlalu singkat.');
      expect(skripsi.reviewerName, 'Kaprodi');
      expect(skripsi.nim, '2024520053');
      expect(skripsi.submittedAt, isNotNull);
    });
  });

  group('ApiService.assetUrl', () {
    test('menggabungkan path relatif dengan alamat server', () {
      expect(
        ApiService.assetUrl('/uploads/covers/a.jpg'),
        '${ApiService.serverUrl}/uploads/covers/a.jpg',
      );
    });

    test('mengembalikan string kosong untuk path kosong', () {
      expect(ApiService.assetUrl(null), '');
      expect(ApiService.assetUrl('   '), '');
    });

    test('tidak mengubah URL absolut', () {
      expect(
        ApiService.assetUrl('https://contoh.ac.id/berkas.pdf'),
        'https://contoh.ac.id/berkas.pdf',
      );
    });
  });

  group('ApiService', () {
    test('mengirim header Authorization saat mengambil skripsi saya', () async {
      String? authorization;

      final client = MockClient((request) async {
        authorization = request.headers['Authorization'];
        return http.Response(
          jsonEncode({
            'message': 'Pengajuan skripsi berhasil diambil',
            'data': {'id': 1, 'judul': 'Judul', 'status': 'diajukan'},
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final data = await ApiService.getMySkripsi(
        token: 'token-rahasia',
        client: client,
      );

      expect(authorization, 'Bearer token-rahasia');
      expect(data, isNotNull);
      expect(data!.judul, 'Judul');
    });

    test('mengembalikan null bila mahasiswa belum punya pengajuan', () async {
      final client = MockClient((request) async {
        return http.Response(
          jsonEncode({'message': 'Belum ada pengajuan', 'data': null}),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      expect(
        await ApiService.getMySkripsi(token: 'x', client: client),
        isNull,
      );
    });

    test('status 401 menjadi UnauthorizedException', () async {
      final client = MockClient((request) async {
        return http.Response(
          jsonEncode({'message': 'Token tidak valid'}),
          401,
          headers: {'content-type': 'application/json'},
        );
      });

      await expectLater(
        ApiService.getMySkripsi(token: 'x', client: client),
        throwsA(isA<UnauthorizedException>()),
      );
    });

    test('login menolak respons tanpa token', () async {
      final client = MockClient((request) async {
        return http.Response(
          jsonEncode({'user': {'nama': 'Tanpa Token'}}),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      await expectLater(
        ApiService.login(
          email: 'a@b.c',
          password: 'x',
          role: 'mahasiswa',
          client: client,
        ),
        throwsA(isA<ApiException>()),
      );
    });
  });

  group('AuthService', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('menyimpan dan memulihkan sesi', () async {
      final auth = AuthService.instance;
      await auth.logout();

      await auth.save(
        token: 'token-123',
        user: {'id': 1, 'nama': 'Barrotut', 'role': 'mahasiswa'},
      );

      expect(auth.isLoggedIn, isTrue);
      expect(auth.nama, 'Barrotut');

      // Simulasikan aplikasi dibuka ulang.
      await auth.logout();
      expect(auth.isLoggedIn, isFalse);

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('auth.token', 'token-123');
      await prefs.setString(
        'auth.user',
        jsonEncode({'id': 1, 'nama': 'Barrotut', 'role': 'mahasiswa'}),
      );

      await auth.load();
      expect(auth.isLoggedIn, isTrue);
      expect(auth.token, 'token-123');
      expect(auth.role, 'mahasiswa');

      await auth.logout();
      expect(auth.isLoggedIn, isFalse);
    });

    test('mengabaikan data sesi yang rusak', () async {
      SharedPreferences.setMockInitialValues({
        'auth.token': 'token-123',
        'auth.user': 'bukan-json',
      });

      final auth = AuthService.instance;
      await auth.load();

      expect(auth.isLoggedIn, isFalse);
    });
  });

  testWidgets('halaman beranda tampil tanpa error', (tester) async {
    await tester.pumpWidget(const RepositoryApp());
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Jelajahi Katalog'), findsOneWidget);
    expect(find.text('Masuk ke akun'), findsOneWidget);
    expect(find.byIcon(Icons.home), findsOneWidget);
    expect(tester.takeException(), isNull);

    // KatalogPage memuat data di initState. Di lingkungan tes request tidak
    // pernah selesai, jadi majukan waktu melewati batas timeout agar tidak
    // ada timer yang menggantung saat tes berakhir.
    await tester.pump(const Duration(seconds: 16));
    expect(tester.takeException(), isNull);
  });

  testWidgets('form login kosong menampilkan pesan validasi', (tester) async {
    await tester.pumpWidget(const RepositoryApp());
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('Akun'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Masuk ke akun'), findsOneWidget);

    final tombolMasuk = find.widgetWithText(ElevatedButton, 'Masuk');
    await tester.ensureVisible(tombolMasuk);
    await tester.pump(const Duration(milliseconds: 100));

    await tester.tap(tombolMasuk);
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Email dan password wajib diisi'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pump(const Duration(seconds: 16));
  });
}

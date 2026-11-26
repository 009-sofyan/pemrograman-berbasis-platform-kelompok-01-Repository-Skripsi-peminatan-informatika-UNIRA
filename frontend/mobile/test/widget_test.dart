import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mobile/main.dart';
import 'package:mobile/models/skripsi.dart';
import 'package:mobile/services/api_service.dart';

void main() {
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
}

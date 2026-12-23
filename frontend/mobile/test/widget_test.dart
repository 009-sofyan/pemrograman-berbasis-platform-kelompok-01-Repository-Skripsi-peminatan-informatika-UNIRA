import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mobile/main.dart';
import 'package:mobile/models/dashboard.dart';
import 'package:mobile/models/mahasiswa.dart';
import 'package:mobile/models/skripsi.dart';
import 'package:mobile/pages/home_page.dart';
import 'package:mobile/services/api_service.dart';
import 'package:mobile/services/auth_service.dart';
import 'package:mobile/services/pdf_service.dart';
import 'package:mobile/widgets/dashboard_ui.dart';
import 'package:mobile/widgets/peminatan_bar_chart.dart';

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
        'nim': '2024000001',
      });

      expect(skripsi.status, 'ditolak');
      expect(skripsi.rejectReason, 'Abstrak terlalu singkat.');
      expect(skripsi.reviewerName, 'Kaprodi');
      expect(skripsi.nim, '2024000001');
      expect(skripsi.submittedAt, isNotNull);
    });
  });

  group('MahasiswaData.fromJson', () {
    test('membaca status penautan SIMAT boolean', () {
      final tertaut = MahasiswaData.fromJson({
        'id': 1,
        'userId': 10,
        'nama': 'Mahasiswa Tertaut',
        'email': 'tertaut@example.test',
        'nim': '24520017',
        'programStudi': 'Informatika',
        'peminatan': 'Business Intelligence',
        'simatLinked': true,
      });
      final lokal = MahasiswaData.fromJson({
        'id': 2,
        'userId': 11,
        'nama': 'Mahasiswa Lokal',
        'email': 'lokal@example.test',
        'nim': '24520018',
        'programStudi': 'Informatika',
        'peminatan': null,
        'simatLinked': false,
      });

      expect(tertaut.simatLinked, isTrue);
      expect(lokal.simatLinked, isFalse);
    });

    test('default false bila simatLinked tidak ada', () {
      final data = MahasiswaData.fromJson({
        'id': 3,
        'userId': 12,
        'nama': 'Mahasiswa Lama',
        'email': 'lama@example.test',
        'nim': '24520019',
        'programStudi': 'Informatika',
      });

      expect(data.simatLinked, isFalse);
    });

    test('memisahkan identitas tampilan SIMAT dari data akun lokal', () {
      final data = MahasiswaData.fromJson({
        'id': 4,
        'userId': 13,
        'nama': 'Nama SIMAT Terverifikasi',
        'email': 'simat@unira.ac.id',
        'nim': '24520020',
        'programStudi': 'Informatika',
        'statusAkademik': 'aktif',
        'peminatan': 'Business Intelligence',
        'simatLinked': true,
        'identitySource': 'simat',
        'localNama': 'Nama Akun Lokal',
        'localEmail': 'lokal@example.test',
        'localNim': '24529999',
        'localProgramStudi': 'Teknik Informatika',
        'localAvatarUrl': '/uploads/avatars/lokal.png',
        'avatarUrl': '/api/auth/simat/photo?t=tiket',
        'avatarSource': 'simat',
        'simatPhotoUrl': '/api/auth/simat/photo?t=tiket',
      });

      expect(data.nama, 'Nama SIMAT Terverifikasi');
      expect(data.email, 'simat@unira.ac.id');
      expect(data.nim, '24520020');
      expect(data.programStudi, 'Informatika');
      expect(data.localNama, 'Nama Akun Lokal');
      expect(data.localEmail, 'lokal@example.test');
      expect(data.localNim, '24529999');
      expect(data.localProgramStudi, 'Teknik Informatika');
      expect(data.avatarSource, 'simat');
      expect(data.fotoUrl, '/api/auth/simat/photo?t=tiket');
      expect(data.hasVerifiedSimatIdentity, isTrue);
    });
  });

  group('PemetaanData', () {
    test('data lama dipisahkan dari BI, SA, dan Belum memilih', () {
      final data = PemetaanData.fromJson({
        'totalMahasiswa': 5,
        'totalMemilih': 4,
        'data': [
          {'peminatan': 'Business Intelligence', 'totalMahasiswa': 1},
          {'peminatan': 'Smart Agriculture', 'totalMahasiswa': 1},
          {'peminatan': null, 'totalMahasiswa': 1},
          {'peminatan': 'Artificial Intelligence', 'totalMahasiswa': 1},
          {'peminatan': 'Software Engineering', 'totalMahasiswa': 1},
        ],
        'byAngkatan': [
          {
            'angkatan': '2024',
            'totalMahasiswa': 5,
            'bi': 1,
            'sa': 1,
            'belumMemilih': 1,
            'lainnya': 2,
          },
        ],
      });

      expect(data.totalMahasiswa, 5);
      expect(data.totalBi, 1);
      expect(data.totalSa, 1);
      expect(data.totalBelumMemilih, 1);
      expect(data.totalLainnya, 2);
      expect(data.totalMemilihValid, 2);
      expect(
        data.peminatanLainnya.map((item) => item.peminatan),
        containsAll(['Artificial Intelligence', 'Software Engineering']),
      );
      expect(data.byAngkatan.single.lainnya, 2);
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

      expect(await ApiService.getMySkripsi(token: 'x', client: client), isNull);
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
          jsonEncode({
            'user': {'nama': 'Tanpa Token'},
          }),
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

    test('register mengirim data mahasiswa tanpa role atau status', () async {
      late http.Request permintaan;
      final client = MockClient((request) async {
        permintaan = request;
        return http.Response(
          jsonEncode({
            'message': 'Pendaftaran diterima, menunggu verifikasi Tendik',
          }),
          201,
          headers: {'content-type': 'application/json'},
        );
      });

      final pesan = await ApiService.register(
        nama: '  Siti Aminah  ',
        email: 'Siti@Unira.AC.id',
        password: 'rahasia123',
        client: client,
      );

      expect(permintaan.method, 'POST');
      expect(permintaan.url.path, '/api/auth/register');
      expect(permintaan.headers['Authorization'], isNull);

      final body = jsonDecode(permintaan.body) as Map<String, dynamic>;
      expect(body['nama'], 'Siti Aminah');
      expect(body['email'], 'siti@unira.ac.id');
      expect(body['password'], 'rahasia123');
      expect(body.containsKey('role'), isFalse);
      expect(body.containsKey('status'), isFalse);
      expect(pesan, contains('menunggu verifikasi Tendik'));
    });

    test('register meneruskan pesan gagal dari server', () async {
      final client = MockClient((request) async {
        return http.Response(
          jsonEncode({'message': 'Email sudah terdaftar'}),
          409,
          headers: {'content-type': 'application/json'},
        );
      });

      await expectLater(
        ApiService.register(
          nama: 'Siti Aminah',
          email: 'siti@unira.ac.id',
          password: 'rahasia123',
          client: client,
        ),
        throwsA(
          isA<ApiException>().having(
            (error) => error.message,
            'message',
            'Email sudah terdaftar',
          ),
        ),
      );
    });
  });

  group('ApiService.downloadSkripsiPdf', () {
    test('memakai token dan endpoint internal dengan progres', () async {
      http.Request? diterima;
      final client = MockClient((request) async {
        diterima = request;
        return http.Response.bytes(
          utf8.encode('%PDF-1.4'),
          200,
          headers: {'content-type': 'application/pdf', 'content-length': '8'},
        );
      });

      final progres = <double>[];
      final bytes = await ApiService.downloadSkripsiPdf(
        id: 7,
        token: 'token-rahasia',
        onProgress: progres.add,
        client: client,
      );

      expect(diterima!.headers['Authorization'], 'Bearer token-rahasia');
      expect(diterima!.url.path, '/api/skripsi/7/file');
      expect(bytes, utf8.encode('%PDF-1.4'));
      expect(progres.last, 1);
    });

    test('tanpa token memakai URL unduhan publik', () async {
      http.Request? diterima;
      final client = MockClient((request) async {
        diterima = request;
        return http.Response.bytes(
          utf8.encode('%PDF-1.4'),
          200,
          headers: {'content-type': 'application/pdf', 'content-length': '8'},
        );
      });

      final bytes = await ApiService.downloadSkripsiPdf(
        id: 7,
        token: null,
        publicUrl: '/api/skripsi/7/download',
        client: client,
      );

      expect(diterima!.headers.containsKey('Authorization'), isFalse);
      expect(diterima!.url.path, '/api/skripsi/7/download');
      expect(bytes, utf8.encode('%PDF-1.4'));
    });
  });

  group('PdfService.namaBerkasAman', () {
    test('membuat nama aman dari judul skripsi', () {
      expect(
        PdfService.namaBerkasAman('Sistem Informasi: Studi Kasus / UNIRA!', 12),
        'sistem-informasi-studi-kasus-unira',
      );
      expect(PdfService.namaBerkasAman('   ', 12), 'skripsi-12');
      expect(PdfService.namaBerkasAman(null, 9), 'skripsi-9');
    });

    test('membatasi panjang nama berkas', () {
      final judul = List.filled(120, 'a').join();
      expect(PdfService.namaBerkasAman(judul, 1).length, lessThanOrEqualTo(80));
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

    test('profil lokal tetap menimpa respons server setelah refresh', () async {
      final auth = AuthService.instance;
      await auth.logout();

      await auth.save(
        token: 'token-123',
        user: {
          'id': 9,
          'nama': 'Nama Server',
          'email': 'mhs@unira.ac.id',
          'role': 'mahasiswa',
        },
      );

      await auth.updateLocalProfile(
        nama: 'Nama Lokal',
        telepon: '08123456789',
        bio: 'Bio lokal',
      );

      expect(auth.nama, 'Nama Lokal');
      expect(auth.telepon, '08123456789');
      expect(auth.bio, 'Bio lokal');

      // Refresh dari server tidak boleh menghapus profil lokal.
      await auth.updateUser({
        'id': 9,
        'nama': 'Nama Server',
        'email': 'mhs@unira.ac.id',
        'role': 'mahasiswa',
      });

      expect(auth.nama, 'Nama Lokal');
      expect(auth.telepon, '08123456789');
      expect(auth.bio, 'Bio lokal');

      await auth.logout();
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

  testWidgets('tautan Daftar Sekarang membuka formulir registrasi', (
    tester,
  ) async {
    await tester.pumpWidget(const RepositoryApp());
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('Akun'));
    await tester.pump(const Duration(milliseconds: 300));

    final tautan = find.text(
      'Belum punya akun? Daftar Sekarang',
      findRichText: true,
    );
    expect(tautan, findsOneWidget);

    await tester.ensureVisible(tautan);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(tautan);
    await tester.pumpAndSettle();

    expect(find.text('Daftar Akun Mahasiswa'), findsOneWidget);
    expect(find.text('Daftar sebagai mahasiswa'), findsOneWidget);
    expect(find.text('Nama lengkap'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Tombol kembali pada AppBar mengembalikan pengguna ke halaman login.
    await tester.tap(find.byTooltip('Kembali ke login'));
    await tester.pumpAndSettle();
    expect(find.text('Masuk ke akun'), findsOneWidget);

    await tester.pump(const Duration(seconds: 16));
  });

  testWidgets('grafik pemetaan menampilkan angkatan dan nilai BI/SA', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PeminatanBarChart(
            data: [
              AngkatanStat(
                angkatan: '2023',
                totalMahasiswa: 10,
                bi: 6,
                sa: 2,
                belumMemilih: 1,
                lainnya: 1,
              ),
              AngkatanStat(
                angkatan: '2024',
                totalMahasiswa: 5,
                bi: 1,
                sa: 4,
                belumMemilih: 0,
                lainnya: 0,
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('2023'), findsOneWidget);
    expect(find.text('2024'), findsOneWidget);
    expect(find.text('6'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('beranda memuat statistik dan grafik pemetaan publik', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = MockClient((request) async {
      final headers = {'content-type': 'application/json; charset=utf-8'};
      if (request.url.path == '/api/skripsi/public') {
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': 1,
                'judul': 'Skripsi BI',
                'abstrak': 'Abstrak.',
                'tahun': 2024,
                'status': 'disetujui',
                'programStudi': 'Informatika',
                'peminatan': 'Business Intelligence',
                'namaMahasiswa': 'Ani',
              },
              {
                'id': 2,
                'judul': 'Skripsi SA',
                'abstrak': 'Abstrak.',
                'tahun': 2023,
                'status': 'disetujui',
                'programStudi': 'Informatika',
                'peminatan': 'Smart Agriculture',
                'namaMahasiswa': 'Budi',
              },
              {
                'id': 3,
                'judul': 'Skripsi BI 2',
                'abstrak': 'Abstrak.',
                'tahun': 2023,
                'status': 'disetujui',
                'programStudi': 'Informatika',
                'peminatan': 'Business Intelligence',
                'namaMahasiswa': 'Citra',
              },
            ],
          }),
          200,
          headers: headers,
        );
      }
      if (request.url.path == '/api/pemetaan') {
        return http.Response(
          jsonEncode({
            'totalMahasiswa': 15,
            'totalMemilih': 12,
            'data': [
              {'peminatan': 'Business Intelligence', 'totalMahasiswa': 7},
              {'peminatan': 'Smart Agriculture', 'totalMahasiswa': 5},
              {'peminatan': null, 'totalMahasiswa': 2},
              {'peminatan': 'Data lama', 'totalMahasiswa': 1},
            ],
            'byAngkatan': [
              {
                'angkatan': '2023',
                'totalMahasiswa': 10,
                'bi': 6,
                'sa': 2,
                'belumMemilih': 1,
                'lainnya': 1,
              },
              {
                'angkatan': '2024',
                'totalMahasiswa': 5,
                'bi': 1,
                'sa': 4,
                'belumMemilih': 0,
                'lainnya': 0,
              },
            ],
          }),
          200,
          headers: headers,
        );
      }
      return http.Response(
        '{"message":"tidak ditemukan"}',
        404,
        headers: headers,
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomePage(onKatalog: () {}, onLogin: () {}, client: client),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Ringkasan repository'), findsOneWidget);
    expect(find.text('Total skripsi'), findsOneWidget);
    expect(find.text('Business Intelligence'), findsWidgets);
    expect(find.text('Smart Agriculture'), findsWidgets);
    expect(find.text('Pemetaan peminatan'), findsOneWidget);
    expect(find.text('Distribusi per angkatan'), findsOneWidget);
    expect(find.text('2023'), findsWidgets);
    expect(find.text('2024'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('badge status SIMAT mengikuti mode dan sumber identitas', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              SimatLinkBadge(
                linked: true,
                identitySource: 'simat',
                mode: 'http',
              ),
              SimatLinkBadge(
                linked: true,
                identitySource: 'simat',
                mode: 'mock',
              ),
              SimatLinkBadge(linked: true, identitySource: 'simat'),
              SimatLinkBadge(
                linked: true,
                identitySource: 'local',
                mode: 'http',
              ),
              SimatLinkBadge(linked: false),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Terverifikasi SIMAT UNIRA'), findsOneWidget);
    expect(find.byIcon(Icons.verified_outlined), findsOneWidget);
    expect(find.text('Mode Simulasi'), findsOneWidget);
    expect(find.text('Identitas SIMAT'), findsOneWidget);
    expect(find.text('Tertaut SIMAT'), findsOneWidget);
    expect(find.text('Akun Lokal'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ProfilAvatar menampilkan inisial saat foto tidak tersedia', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ProfilAvatar(nama: 'Siti Aminah'),
        ),
      ),
    );

    expect(find.text('S'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pilihan metode login SIMAT hanya tampil untuk mahasiswa', (
    tester,
  ) async {
    await tester.pumpWidget(const RepositoryApp());
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('Akun'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Akun Lokal'), findsOneWidget);
    expect(find.text('SIMAT UNIRA'), findsOneWidget);

    // Tendik dan Kaprodi tetap memakai akun lokal.
    await tester.tap(find.text('Kaprodi'));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Akun Lokal'), findsNothing);
    expect(find.text('SIMAT UNIRA'), findsNothing);

    await tester.pump(const Duration(seconds: 16));
    expect(tester.takeException(), isNull);
  });
}

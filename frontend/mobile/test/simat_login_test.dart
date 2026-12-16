import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mobile/models/simat_login.dart';
import 'package:mobile/services/api_service.dart';
import 'package:mobile/services/auth_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ApiService.getSimatConfig', () {
    test('memakai endpoint backend dan membaca status kesiapan', () async {
      late http.Request permintaan;
      final client = MockClient((request) async {
        permintaan = request;
        return http.Response(
          jsonEncode({
            'enabled': true,
            'mode': 'http',
            'prodiConfigured': true,
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final config = await ApiService.getSimatConfig(client: client);

      expect(permintaan.method, 'GET');
      expect(permintaan.url.path, '/api/auth/simat/config');
      expect(config['enabled'], isTrue);
      expect(config['mode'], 'http');
    });
  });

  group('ApiService.loginSimat', () {
    test(
      'mengirim NIM dan password tanpa memanggil API SIMAT langsung',
      () async {
        late http.Request permintaan;
        final client = MockClient((request) async {
          permintaan = request;
          return http.Response(
            jsonEncode({
              'message': 'Login SIMAT berhasil',
              'token': 'jwt-repository',
              'user': {
                'id': 7,
                'nama': 'Mahasiswa SIMAT',
                'role': 'mahasiswa',
                'nim': '2024000001',
                'programStudi': 'Informatika',
                'authProvider': 'simat',
                'simatVerified': true,
                'identityLocked': true,
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        });

        final hasil = await ApiService.loginSimat(
          nim: ' 2024000001 ',
          password: 'sandi-simat',
          client: client,
        );

        expect(permintaan.method, 'POST');
        expect(permintaan.url.path, '/api/auth/simat/login');
        expect(permintaan.headers['Authorization'], isNull);
        expect(jsonDecode(permintaan.body), {
          'nim': '2024000001',
          'password': 'sandi-simat',
        });

        expect(hasil.status, SimatLoginStatus.active);
        expect(hasil.token, 'jwt-repository');
        expect(hasil.user?['authProvider'], 'simat');
        expect(hasil.user?.containsKey('password'), isFalse);
      },
    );

    test('202 menjadi status pending, bukan error kredensial', () async {
      final client = MockClient((_) async {
        return http.Response(
          jsonEncode({
            'message': 'Identitas SIMAT terverifikasi. Akun kamu menunggu verifikasi Tendik.',
            'pending': true,
          }),
          202,
          headers: {'content-type': 'application/json'},
        );
      });

      final hasil = await ApiService.loginSimat(
        nim: '2024000001',
        password: 'x',
        client: client,
      );

      expect(hasil.status, SimatLoginStatus.pending);
      expect(hasil.token, isNull);
      expect(hasil.message, contains('menunggu verifikasi Tendik'));
    });

    test('424 menjadi profil belum terverifikasi tanpa sesi', () async {
      final client = MockClient((_) async {
        return http.Response(
          jsonEncode({
            'message': 'Autentikasi SIMAT berhasil, tetapi profil mahasiswa belum dapat diverifikasi.',
            'verified': false,
          }),
          424,
          headers: {'content-type': 'application/json'},
        );
      });

      final hasil = await ApiService.loginSimat(
        nim: '2024000001',
        password: 'x',
        client: client,
      );

      expect(hasil.status, SimatLoginStatus.unverified);
      expect(hasil.token, isNull);
      expect(hasil.user, isNull);
      expect(hasil.message, contains('belum dapat diverifikasi'));
    });

    test('403 menjadi peninjauan Tendik', () async {
      final client = MockClient((_) async {
        return http.Response(
          jsonEncode({
            'message':
                'Email SIMAT sudah terhubung ke akun Repository lain. '
                'Hubungi Tendik untuk peninjauan.',
          }),
          403,
          headers: {'content-type': 'application/json'},
        );
      });

      final hasil = await ApiService.loginSimat(
        nim: '2024000001',
        password: 'x',
        client: client,
      );

      expect(hasil.status, SimatLoginStatus.review);
      expect(hasil.message, contains('peninjauan'));
    });

    test('401 kredensial salah tetap menjadi ApiException', () async {
      final client = MockClient((_) async {
        return http.Response(
          jsonEncode({'message': 'NIM atau password SIMAT salah.'}),
          401,
          headers: {'content-type': 'application/json'},
        );
      });

      await expectLater(
        ApiService.loginSimat(
          nim: '2024000001',
          password: 'salah',
          client: client,
        ),
        throwsA(
          isA<ApiException>().having(
            (error) => error.message,
            'message',
            'NIM atau password SIMAT salah.',
          ),
        ),
      );
    });
  });

  group('AuthService identitas SIMAT', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await AuthService.instance.logout();
    });

    test('nama SIMAT tidak dapat ditimpa profil lokal', () async {
      final auth = AuthService.instance;

      await auth.save(
        token: 'jwt-repository',
        user: {
          'id': 7,
          'nama': 'Nama Resmi SIMAT',
          'email': 'mhs@unira.ac.id',
          'role': 'mahasiswa',
          'nim': '2024000001',
          'programStudi': 'Informatika',
          'angkatan': '2024',
          'statusAkademik': 'Aktif',
          'authProvider': 'simat',
          'simatVerified': true,
          'identityLocked': true,
          'simatMode': 'http',
        },
      );

      await auth.updateLocalProfile(
        nama: 'Nama Lokal Palsu',
        telepon: '08123456789',
        bio: 'Bio lokal',
      );

      expect(auth.nama, 'Nama Resmi SIMAT');
      expect(auth.telepon, '08123456789');
      expect(auth.bio, 'Bio lokal');
      expect(auth.isSimat, isTrue);
      expect(auth.identityLocked, isTrue);
      expect(auth.nim, '2024000001');
      expect(auth.programStudi, 'Informatika');
      expect(auth.angkatan, '2024');
      expect(auth.statusAkademik, 'Aktif');
    });

    test('mode SIMAT dipertahankan setelah refresh /auth/me', () async {
      final auth = AuthService.instance;

      await auth.save(
        token: 'jwt-repository',
        user: {
          'id': 8,
          'nama': 'Mahasiswa SIMAT',
          'role': 'mahasiswa',
          'authProvider': 'simat',
          'simatVerified': true,
          'simatMode': 'http',
        },
      );

      await auth.updateUser({
        'id': 8,
        'nama': 'Mahasiswa SIMAT',
        'role': 'mahasiswa',
        'authProvider': 'simat',
        'simatVerified': true,
      });

      expect(auth.simatMode, 'http');
      expect(auth.isSimat, isTrue);
    });
  });
}

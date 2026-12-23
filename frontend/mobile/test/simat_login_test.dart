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

  group('ApiService tautan SIMAT', () {
    test('mengambil antrean penautan beserta target dan counts', () async {
      late http.Request permintaan;
      final client = MockClient((request) async {
        permintaan = request;
        return http.Response(
          jsonEncode({
            'message': 'Daftar permintaan penautan SIMAT berhasil diambil',
            'data': [
              {
                'id': 11,
                'provider': 'simat',
                'providerUserId': '2024000001',
                'simatNama': 'Mahasiswa SIMAT',
                'simatEmail': 'mhs@unira.ac.id',
                'simatProgramStudi': 'Informatika',
                'simatStatusAkademik': 'Aktif',
                'targetUserId': 21,
                'isNewAccount': true,
                'status': 'PENDING',
                'requestedAt': '2026-12-20T10:00:00.000Z',
                'reviewedAt': null,
                'rejectReason': null,
                'target': {
                  'id': 21,
                  'nama': 'Mahasiswa SIMAT',
                  'email': 'mhs@unira.ac.id',
                  'role': 'mahasiswa',
                  'status': 'PENDING_VERIFICATION',
                  'claimNim': '2024000001',
                  'nim': null,
                },
              },
            ],
            'total': 1,
            'page': 2,
            'limit': 5,
            'counts': {'PENDING': 1, 'APPROVED': 2, 'REJECTED': 0},
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final hasil = await ApiService.getSimatLinkRequests(
        token: 'jwt-tendik',
        status: 'PENDING',
        q: '2024',
        page: 2,
        limit: 5,
        client: client,
      );

      expect(permintaan.method, 'GET');
      expect(permintaan.url.path, '/api/tendik/tautan-simat');
      expect(permintaan.url.queryParameters['status'], 'PENDING');
      expect(permintaan.url.queryParameters['q'], '2024');
      expect(permintaan.url.queryParameters['page'], '2');
      expect(permintaan.url.queryParameters['limit'], '5');
      expect(permintaan.headers['Authorization'], 'Bearer jwt-tendik');

      expect(hasil.total, 1);
      expect(hasil.countOf('PENDING'), 1);
      expect(hasil.countOf('APPROVED'), 2);
      expect(hasil.items.single.simatNama, 'Mahasiswa SIMAT');
      expect(hasil.items.single.isNewAccount, isTrue);
      expect(hasil.items.single.statusLabel, 'Menunggu');
      expect(hasil.items.single.target?.claimNim, '2024000001');
      expect(hasil.items.single.target?.statusLabel, 'Menunggu verifikasi');
    });

    test('mengambil antrean verifikasi gabungan dengan kategori dan item campuran', () async {
      late http.Request permintaan;
      final client = MockClient((request) async {
        permintaan = request;
        return http.Response(
          jsonEncode({
            'message': 'Antrean verifikasi mahasiswa berhasil diambil',
            'kategori': 'SEMUA',
            'data': [
              {
                'uid': 'lokal:31',
                'kategori': 'LOKAL',
                'status': 'PENDING_VERIFICATION',
                'registration': {
                  'id': 31,
                  'nama': 'Pendaftar Lokal',
                  'email': 'lokal@example.test',
                  'nimClaim': '2024000031',
                  'programStudiClaim': 'Informatika',
                  'createdAt': '2026-12-20T10:00:00.000Z',
                  'status': 'PENDING_VERIFICATION',
                  'verifiedAt': null,
                  'rejectReason': null,
                },
              },
              {
                'uid': 'simat:41',
                'kategori': 'SIMAT',
                'status': 'PENDING_VERIFICATION',
                'link': {
                  'id': 41,
                  'provider': 'simat',
                  'providerUserId': '2024000041',
                  'simatNama': 'Pendaftar SIMAT',
                  'simatEmail': 'simat@unira.ac.id',
                  'simatProgramStudi': 'Informatika',
                  'simatStatusAkademik': 'Aktif',
                  'targetUserId': 51,
                  'isNewAccount': true,
                  'status': 'PENDING',
                  'requestedAt': '2026-12-20T11:00:00.000Z',
                  'reviewedAt': null,
                  'rejectReason': null,
                  'target': {
                    'id': 51,
                    'nama': 'Pendaftar SIMAT',
                    'email': 'simat@unira.ac.id',
                    'role': 'mahasiswa',
                    'status': 'PENDING_VERIFICATION',
                    'claimNim': '2024000041',
                    'nim': null,
                  },
                },
              },
            ],
            'total': 2,
            'page': 1,
            'limit': 10,
            'counts': {
              'ACTIVE': 0,
              'PENDING_VERIFICATION': 2,
              'REJECTED': 0,
            },
            'pendingByCategory': {'SEMUA': 2, 'LOKAL': 1, 'SIMAT': 1},
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final hasil = await ApiService.getVerificationQueue(
        token: 'jwt-tendik',
        kategori: 'SEMUA',
        status: 'PENDING_VERIFICATION',
        q: 'Pendaftar',
        page: 1,
        limit: 10,
        client: client,
      );

      expect(permintaan.method, 'GET');
      expect(permintaan.url.path, '/api/tendik/antrean-verifikasi');
      expect(permintaan.url.queryParameters['kategori'], 'SEMUA');
      expect(
        permintaan.url.queryParameters['status'],
        'PENDING_VERIFICATION',
      );
      expect(permintaan.url.queryParameters['q'], 'Pendaftar');
      expect(permintaan.url.queryParameters['page'], '1');
      expect(permintaan.url.queryParameters['limit'], '10');
      expect(permintaan.headers['Authorization'], 'Bearer jwt-tendik');

      expect(hasil.total, 2);
      expect(hasil.kategori, 'SEMUA');
      expect(hasil.countOf('PENDING_VERIFICATION'), 2);
      expect(hasil.pendingOf('SEMUA'), 2);
      expect(hasil.pendingOf('LOKAL'), 1);
      expect(hasil.pendingOf('SIMAT'), 1);

      final lokal = hasil.items[0];
      expect(lokal.isLocal, isTrue);
      expect(lokal.kategoriLabel, 'Registrasi Lokal');
      expect(lokal.nama, 'Pendaftar Lokal');
      expect(lokal.statusLabel, 'Menunggu');
      expect(lokal.accountId, 31);

      final simat = hasil.items[1];
      expect(simat.isSimat, isTrue);
      expect(simat.kategoriLabel, 'SIMAT UNIRA');
      expect(simat.nama, 'Pendaftar SIMAT');
      expect(simat.link?.providerUserId, '2024000041');
      expect(simat.link?.target?.id, 51);
      expect(simat.accountId, 51);
    });

    test('menyetujui dan menolak permintaan penautan', () async {
      final permintaan = <http.Request>[];
      final client = MockClient((request) async {
        permintaan.add(request);
        return http.Response(
          jsonEncode({'message': 'ok'}),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      await ApiService.approveSimatLinkRequest(
        id: 11,
        token: 'jwt-tendik',
        client: client,
      );
      await ApiService.rejectSimatLinkRequest(
        id: 12,
        token: 'jwt-tendik',
        alasan: '  data belum sesuai  ',
        client: client,
      );

      expect(permintaan, hasLength(2));
      expect(permintaan[0].method, 'POST');
      expect(permintaan[0].url.path, '/api/tendik/tautan-simat/11/setujui');
      expect(permintaan[0].headers['Authorization'], 'Bearer jwt-tendik');
      expect(jsonDecode(permintaan[0].body), {});

      expect(permintaan[1].method, 'POST');
      expect(permintaan[1].url.path, '/api/tendik/tautan-simat/12/tolak');
      expect(permintaan[1].headers['Authorization'], 'Bearer jwt-tendik');
      expect(jsonDecode(permintaan[1].body), {'alasan': 'data belum sesuai'});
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

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/simat_login.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import 'dashboard/dashboard_page.dart';
import 'registrasi_mahasiswa_page.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, this.onKatalog});

  final VoidCallback? onKatalog;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final emailController = TextEditingController();
  final nimController = TextEditingController();
  final passwordController = TextEditingController();

  String role = 'mahasiswa';

  /// Metode login mahasiswa: `local` (email + password Repository) atau
  /// `simat` (NIM + password SIMAT UNIRA).
  String metode = 'local';

  bool isLoading = false;
  bool sembunyikanPassword = true;

  bool memuatKonfigurasiSimat = true;
  bool simatAktif = false;
  String? simatMode;

  String? errorMessage;
  String? warningMessage;
  String warningTitle = 'Informasi';

  bool get simatSelected => role == 'mahasiswa' && metode == 'simat';

  @override
  void initState() {
    super.initState();
    _muatProfil();
    _muatKonfigurasiSimat();
  }

  @override
  void dispose() {
    emailController.dispose();
    nimController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  /// Menyegarkan profil dari server bila sesi tersimpan masih valid.
  Future<void> _muatProfil() async {
    final auth = AuthService.instance;
    final session = auth.token;
    if (session == null) return;

    try {
      final user = await ApiService.me(token: session);
      if (auth.token == session) await auth.updateUser(user);
    } on UnauthorizedException {
      if (auth.token == session) await auth.logout();
    } catch (_) {
      // Biarkan sesi tersimpan tetap dipakai saat offline.
    }
  }

  /// Memeriksa kesiapan SIMAT dari backend. Pilihan SIMAT tidak ditampilkan
  /// aktif bila backend menyatakan fitur belum siap.
  Future<void> _muatKonfigurasiSimat() async {
    try {
      final config = await ApiService.getSimatConfig();
      if (!mounted) return;
      setState(() {
        simatAktif = config['enabled'] == true;
        simatMode = config['mode']?.toString();
        memuatKonfigurasiSimat = false;
        if (!simatAktif && metode == 'simat') metode = 'local';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        simatAktif = false;
        memuatKonfigurasiSimat = false;
      });
    }
  }

  void _bersihkanPesan() {
    errorMessage = null;
    warningMessage = null;
  }

  Future<void> prosesLogin() async {
    if (isLoading) return;

    final memakaiSimat = simatSelected;

    if (memakaiSimat) {
      final nim = nimController.text.trim();
      if (nim.isEmpty) {
        setState(() {
          _bersihkanPesan();
          errorMessage = 'NIM wajib diisi';
        });
        return;
      }
      if (!RegExp(r'^\d{5,20}$').hasMatch(nim)) {
        setState(() {
          _bersihkanPesan();
          errorMessage = 'NIM harus terdiri dari 5–20 digit angka';
        });
        return;
      }
      if (passwordController.text.isEmpty) {
        setState(() {
          _bersihkanPesan();
          errorMessage = 'Password SIMAT wajib diisi';
        });
        return;
      }
    } else if (emailController.text.trim().isEmpty ||
        passwordController.text.isEmpty) {
      setState(() {
        _bersihkanPesan();
        errorMessage = 'Email dan password wajib diisi';
      });
      return;
    }

    setState(() {
      isLoading = true;
      _bersihkanPesan();
    });

    try {
      if (memakaiSimat) {
        final hasil = await ApiService.loginSimat(
          nim: nimController.text,
          password: passwordController.text,
        );

        switch (hasil.status) {
          case SimatLoginStatus.active:
            final token = hasil.token;
            final profil = hasil.user;
            if (token == null || token.isEmpty || profil == null) {
              throw ApiException(
                'Respons login SIMAT dari server tidak lengkap.',
              );
            }

            final user = Map<String, dynamic>.from(profil);
            if ((simatMode ?? '').isNotEmpty) {
              user['simatMode'] = simatMode;
            }
            await AuthService.instance.save(token: token, user: user);
            if (!mounted) return;
            passwordController.clear();
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Login berhasil. Selamat datang, ${user['nama'] ?? ''}',
                ),
                backgroundColor: Colors.green,
              ),
            );
            return;

          case SimatLoginStatus.pending:
            if (!mounted) return;
            setState(() {
              warningTitle = 'Menunggu verifikasi Tendik';
              warningMessage = hasil.message;
              errorMessage = null;
              passwordController.clear();
            });
            return;

          case SimatLoginStatus.unverified:
            if (!mounted) return;
            setState(() {
              warningTitle = 'Profil belum terverifikasi';
              warningMessage = hasil.message;
              errorMessage = null;
              passwordController.clear();
            });
            return;

          case SimatLoginStatus.review:
            if (!mounted) return;
            setState(() {
              _bersihkanPesan();
              errorMessage = hasil.message;
              passwordController.clear();
            });
            return;
        }
      }

      final hasil = await ApiService.login(
        email: emailController.text,
        password: passwordController.text,
        role: role,
      );

      final token = hasil['token']?.toString();
      final user = hasil['user'];

      if (token == null || token.isEmpty || user is! Map<String, dynamic>) {
        throw ApiException('Respons login dari server tidak lengkap.');
      }

      await AuthService.instance.save(token: token, user: user);

      if (!mounted) return;
      passwordController.clear();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Login berhasil. Selamat datang, ${user['nama'] ?? ''}',
          ),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _bersihkanPesan();
        errorMessage = e is ApiException ? e.message : ApiService.pesanRamah(e);
        passwordController.clear();
      });
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  /// Membuka formulir registrasi mahasiswa. Bila pengguna kembali setelah
  /// mendaftar, email diisikan otomatis dan role dipaksa mahasiswa.
  Future<void> _bukaRegistrasi() async {
    if (isLoading) return;

    final email = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const RegistrasiMahasiswaPage()),
    );

    if (!mounted || email == null) return;

    emailController.text = email;
    setState(() {
      role = 'mahasiswa';
      metode = 'local';
      _bersihkanPesan();
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Akun $email menunggu verifikasi Tendik. '
          'Silakan masuk setelah disetujui.',
        ),
        backgroundColor: const Color(0xFF49358A),
      ),
    );
  }

  Future<void> _keluar() async {
    emailController.clear();
    nimController.clear();
    passwordController.clear();
    setState(() {
      _bersihkanPesan();
      sembunyikanPassword = true;
      metode = 'local';
    });
    await AuthService.instance.logout();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AuthService.instance,
      builder: (context, _) {
        final auth = AuthService.instance;

        return auth.isLoggedIn
            ? DashboardPage(
                auth: auth,
                onLogout: _keluar,
                onKatalog: widget.onKatalog,
              )
            : halamanLogin();
      },
    );
  }

  Widget halamanLogin() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF392574), Color(0xFF12384A)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(24),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.school_outlined, size: 48, color: Color(0xFFB39AFF)),
                SizedBox(height: 16),
                Text(
                  'REPOSITORY SKRIPSI',
                  style: TextStyle(
                    color: Color(0xFFA5A8C5),
                    fontSize: 12,
                    letterSpacing: 2,
                  ),
                ),
                SizedBox(height: 12),
                Text(
                  'Satu ruang untuk skripsi & peminatan risetmu.',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    height: 1.3,
                  ),
                ),
                SizedBox(height: 12),
                Text(
                  'Peminatan Informatika UNIRA',
                  style: TextStyle(color: Color(0xFFA5A8C5)),
                ),
              ],
            ),
          ),

          const SizedBox(height: 28),

          const Text(
            'Masuk ke akun',
            style: TextStyle(
              color: Colors.white,
              fontSize: 26,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 8),

          const Text(
            'Pilih role dan masukkan akun kamu.',
            style: TextStyle(color: Color(0xFFA5A8C5)),
          ),

          const SizedBox(height: 24),

          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              pilihanRole('Mahasiswa', 'mahasiswa'),
              pilihanRole('Kaprodi', 'kaprodi'),
              pilihanRole('Tendik', 'tendik'),
            ],
          ),

          if (role == 'mahasiswa') ...[
            const SizedBox(height: 18),
            _pilihanMetode(),
          ],

          const SizedBox(height: 24),

          if (simatSelected) ...[
            const Text('NIM'),
            const SizedBox(height: 8),
            TextField(
              controller: nimController,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.next,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(20),
              ],
              decoration: dekorasiInput('Masukkan NIM', Icons.badge_outlined),
            ),
          ] else ...[
            const Text('Email'),
            const SizedBox(height: 8),
            TextField(
              controller: emailController,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              decoration: dekorasiInput('Masukkan email', Icons.email_outlined),
            ),
          ],

          const SizedBox(height: 18),

          Text(simatSelected ? 'Password SIMAT' : 'Password'),
          const SizedBox(height: 8),

          TextField(
            controller: passwordController,
            obscureText: sembunyikanPassword,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) {
              if (!isLoading) prosesLogin();
            },
            decoration:
                dekorasiInput(
                  simatSelected
                      ? 'Masukkan password SIMAT'
                      : 'Masukkan password',
                  Icons.lock_outline,
                ).copyWith(
                  suffixIcon: IconButton(
                    icon: Icon(
                      sembunyikanPassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                    onPressed: () {
                      setState(() {
                        sembunyikanPassword = !sembunyikanPassword;
                      });
                    },
                  ),
                ),
          ),

          const SizedBox(height: 16),

          if (warningMessage != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF3B3320),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF6B5A2A)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.shield_outlined,
                        color: Color(0xFFFBBF24),
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          warningTitle,
                          style: const TextStyle(
                            color: Color(0xFFFBBF24),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    warningMessage!,
                    style: const TextStyle(
                      color: Color(0xFFFDE68A),
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),

          if (errorMessage != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF48252F),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                errorMessage!,
                style: const TextStyle(color: Color(0xFFFFA0A0)),
              ),
            ),

          const SizedBox(height: 20),

          SizedBox(
            width: double.infinity,
            height: 54,
            child: ElevatedButton(
              onPressed: isLoading ? null : prosesLogin,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF8054ED),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: isLoading
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : Text(
                      simatSelected ? 'Masuk dengan SIMAT UNIRA' : 'Masuk',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
            ),
          ),

          const SizedBox(height: 6),

          Center(
            child: TextButton(
              onPressed: isLoading ? null : _bukaRegistrasi,
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFB39AFF),
              ),
              child: Text.rich(
                TextSpan(
                  text: 'Belum punya akun? ',
                  style: const TextStyle(color: Color(0xFFA5A8C5)),
                  children: const [
                    TextSpan(
                      text: 'Daftar Sekarang',
                      style: TextStyle(
                        color: Color(0xFFB39AFF),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Pemilih metode login, hanya untuk mahasiswa.
  Widget _pilihanMetode() {
    final simatBisaDipilih = simatAktif && !memuatKonfigurasiSimat;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF101326),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF30334A)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Metode login mahasiswa',
                  style: TextStyle(
                    color: Color(0xFFA5A8C5),
                    fontSize: 11,
                    letterSpacing: 1,
                  ),
                ),
              ),
              if (simatAktif)
                const Row(
                  children: [
                    Icon(
                      Icons.verified_user_outlined,
                      color: Color(0xFF48D5EF),
                      size: 14,
                    ),
                    SizedBox(width: 4),
                    Text(
                      'SIMAT aktif',
                      style: TextStyle(
                        color: Color(0xFF48D5EF),
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              pilihanMetode(
                'Akun Lokal',
                'local',
                Icons.email_outlined,
                enabled: true,
              ),
              pilihanMetode(
                'SIMAT UNIRA',
                'simat',
                Icons.verified_user_outlined,
                enabled: simatBisaDipilih,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                simatAktif ? Icons.shield_outlined : Icons.info_outline,
                color: simatAktif
                    ? const Color(0xFF48D5EF)
                    : const Color(0xFFFBBF24),
                size: 15,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _keteranganMetode(),
                  style: const TextStyle(
                    color: Color(0xFFA5A8C5),
                    fontSize: 11,
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _keteranganMetode() {
    if (memuatKonfigurasiSimat) {
      return 'Memeriksa ketersediaan login SIMAT…';
    }
    if (!simatAktif) {
      return 'Login SIMAT UNIRA belum diaktifkan. Gunakan akun lokal '
          'Repository.';
    }
    if (simatMode == 'mock') {
      return 'Mode simulasi: kredensial diuji dengan data mock, bukan API '
          'SIMAT resmi.';
    }
    return 'Masuk dengan NIM dan password SIMAT UNIRA. Password hanya dipakai '
        'selama proses login dan tidak disimpan.';
  }

  Widget pilihanRole(String label, String value) {
    return ChoiceChip(
      label: Text(label),
      selected: role == value,
      selectedColor: const Color(0xFF49358A),
      backgroundColor: const Color(0xFF171A30),
      onSelected: isLoading
          ? null
          : (_) {
              setState(() {
                role = value;
                if (value != 'mahasiswa') metode = 'local';
                _bersihkanPesan();
                passwordController.clear();
              });
            },
    );
  }

  Widget pilihanMetode(
    String label,
    String value,
    IconData icon, {
    required bool enabled,
  }) {
    final aktif = metode == value;
    return ChoiceChip(
      avatar: Icon(
        icon,
        size: 16,
        color: aktif ? Colors.white : const Color(0xFFA5A8C5),
      ),
      label: Text(label),
      selected: aktif,
      selectedColor: const Color(0xFF49358A),
      backgroundColor: const Color(0xFF171A30),
      onSelected: !enabled || isLoading
          ? null
          : (_) {
              setState(() {
                metode = value;
                _bersihkanPesan();
                passwordController.clear();
                sembunyikanPassword = true;
              });
            },
    );
  }

  InputDecoration dekorasiInput(String hint, IconData icon) {
    return InputDecoration(
      hintText: hint,
      prefixIcon: Icon(icon),
      filled: true,
      fillColor: const Color(0xFF171A30),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
    );
  }
}

import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../services/auth_service.dart';
import 'skripsi_saya_page.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final emailController = TextEditingController();
  final passwordController = TextEditingController();

  String role = 'mahasiswa';
  bool isLoading = false;
  bool sembunyikanPassword = true;

  String? errorMessage;

  @override
  void initState() {
    super.initState();
    _muatProfil();
  }

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  /// Menyegarkan profil dari server bila sesi tersimpan masih valid.
  Future<void> _muatProfil() async {
    final auth = AuthService.instance;
    if (!auth.isLoggedIn) return;

    try {
      final user = await ApiService.me(token: auth.token!);
      await auth.updateUser(user);
    } on UnauthorizedException {
      await auth.logout();
    } catch (_) {
      // Biarkan sesi tersimpan tetap dipakai saat offline.
    }
  }

  Future<void> prosesLogin() async {
    if (emailController.text.trim().isEmpty ||
        passwordController.text.isEmpty) {
      setState(() {
        errorMessage = 'Email dan password wajib diisi';
      });
      return;
    }

    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {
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
        errorMessage = e is ApiException
            ? e.message
            : ApiService.pesanRamah(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  Future<void> _keluar() async {
    passwordController.clear();
    await AuthService.instance.logout();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AuthService.instance,
      builder: (context, _) {
        final auth = AuthService.instance;

        return auth.isLoggedIn ? halamanAkun(auth) : halamanLogin();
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
                colors: [
                  Color(0xFF392574),
                  Color(0xFF12384A),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(24),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.school_outlined,
                  size: 48,
                  color: Color(0xFFB39AFF),
                ),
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
                  style: TextStyle(
                    color: Color(0xFFA5A8C5),
                  ),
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
            style: TextStyle(
              color: Color(0xFFA5A8C5),
            ),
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

          const SizedBox(height: 24),

          const Text('Email'),
          const SizedBox(height: 8),

          TextField(
            controller: emailController,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            decoration: dekorasiInput(
              'Masukkan email',
              Icons.email_outlined,
            ),
          ),

          const SizedBox(height: 18),

          const Text('Password'),
          const SizedBox(height: 8),

          TextField(
            controller: passwordController,
            obscureText: sembunyikanPassword,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) {
              if (!isLoading) prosesLogin();
            },
            decoration: dekorasiInput(
              'Masukkan password',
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
                style: const TextStyle(
                  color: Color(0xFFFFA0A0),
                ),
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
                  : const Text(
                      'Masuk',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget halamanAkun(AuthService auth) {
    final avatar = ApiService.assetUrl(auth.avatarUrl);
    final nama = auth.nama.isEmpty ? 'Pengguna' : auth.nama;
    final inisial = nama.trim().isEmpty ? '?' : nama.trim()[0].toUpperCase();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          CircleAvatar(
            radius: 45,
            backgroundColor: const Color(0xFF49358A),
            backgroundImage: avatar.isEmpty ? null : NetworkImage(avatar),
            child: avatar.isEmpty
                ? Text(
                    inisial,
                    style: const TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  )
                : null,
          ),

          const SizedBox(height: 20),

          Text(
            nama,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),

          const SizedBox(height: 6),

          Text(
            auth.email,
            style: const TextStyle(
              color: Color(0xFFA5A8C5),
            ),
          ),

          const SizedBox(height: 12),

          Chip(
            label: Text(_labelRole(auth.role).toUpperCase()),
          ),

          const SizedBox(height: 28),

          if (auth.role == 'mahasiswa') ...[
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const SkripsiSayaPage(),
                    ),
                  );
                },
                icon: const Icon(Icons.assignment_outlined),
                label: const Text('Skripsi Saya'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF8054ED),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
          ] else ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF14162B),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: const Color(0xFF30334A),
                ),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.info_outline,
                    color: Color(0xFFB39AFF),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Fitur pengelolaan (verifikasi & persetujuan) '
                      'tersedia di versi web.',
                      style: TextStyle(
                        color: Color(0xFFA5A8C5),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _keluar,
              icon: const Icon(Icons.logout),
              label: const Text('Keluar'),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _labelRole(String role) {
    switch (role) {
      case 'mahasiswa':
        return 'Mahasiswa';
      case 'kaprodi':
        return 'Kaprodi';
      case 'tendik':
        return 'Tendik';
      default:
        return role.isEmpty ? '-' : role;
    }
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
              });
            },
    );
  }

  InputDecoration dekorasiInput(
    String hint,
    IconData icon,
  ) {
    return InputDecoration(
      hintText: hint,
      prefixIcon: Icon(icon),
      filled: true,
      fillColor: const Color(0xFF171A30),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
      ),
    );
  }
}

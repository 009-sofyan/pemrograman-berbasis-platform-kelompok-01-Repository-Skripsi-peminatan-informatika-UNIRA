import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../widgets/dashboard_ui.dart';

/// Formulir registrasi akun mahasiswa baru.
///
/// Alurnya sama dengan versi web: aplikasi hanya mengirim nama, email, dan
/// password. Backend selalu membuat akun ber-role `mahasiswa` dengan status
/// `PENDING_VERIFICATION`, lalu Tendik memverifikasi lewat halaman
/// "Verifikasi Pendaftaran".
class RegistrasiMahasiswaPage extends StatefulWidget {
  const RegistrasiMahasiswaPage({super.key});

  @override
  State<RegistrasiMahasiswaPage> createState() =>
      _RegistrasiMahasiswaPageState();
}

class _RegistrasiMahasiswaPageState extends State<RegistrasiMahasiswaPage> {
  final _formKey = GlobalKey<FormState>();
  final namaController = TextEditingController();
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  final konfirmasiController = TextEditingController();

  bool _memuat = false;
  bool _sembunyikanPassword = true;
  String? _error;
  String? _emailTerdaftar;

  static const _regexEmail = r'^[^\s@]+@[^\s@]+\.[^\s@]+$';

  @override
  void dispose() {
    namaController.dispose();
    emailController.dispose();
    passwordController.dispose();
    konfirmasiController.dispose();
    super.dispose();
  }

  Future<void> _daftar() async {
    if (_memuat) return;

    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _memuat = true;
      _error = null;
    });

    try {
      final pesan = await ApiService.register(
        nama: namaController.text,
        email: emailController.text,
        password: passwordController.text,
      );

      if (!mounted) return;

      final email = emailController.text.trim().toLowerCase();
      setState(() {
        _memuat = false;
        _emailTerdaftar = email;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(pesan),
          backgroundColor: const Color(0xFF2E9E6B),
        ),
      );
    } catch (error) {
      if (!mounted) return;

      final pesan = error is ApiException
          ? error.message
          : ApiService.pesanRamah(error);
      setState(() {
        _memuat = false;
        _error = pesan;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(pesan),
          backgroundColor: const Color(0xFFB34040),
        ),
      );
    }
  }

  void _kembaliKeLogin() {
    Navigator.of(context).pop(_emailTerdaftar);
  }

  void _hapusError() {
    if (_error == null) return;
    setState(() => _error = null);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: warnaBg,
      appBar: AppBar(
        backgroundColor: warnaCard,
        foregroundColor: Colors.white,
        leading: IconButton(
          tooltip: 'Kembali ke login',
          onPressed: _kembaliKeLogin,
          icon: const Icon(Icons.arrow_back),
        ),
        title: const Text('Daftar Akun Mahasiswa'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: _emailTerdaftar == null
              ? _bangunFormulir()
              : _bangunSukses(_emailTerdaftar!),
        ),
      ),
    );
  }

  Widget _bangunFormulir() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF392574), Color(0xFF12384A)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(22),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.school_outlined, size: 40, color: warnaAccent),
              SizedBox(height: 14),
              Text(
                'REGISTRASI MAHASISWA',
                style: TextStyle(
                  color: warnaMuted,
                  fontSize: 11,
                  letterSpacing: 2,
                ),
              ),
              SizedBox(height: 10),
              Text(
                'Buat akun untuk mengajukan skripsi.',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  height: 1.3,
                ),
              ),
              SizedBox(height: 8),
              Text(
                'Setelah mendaftar, hubungi Tendik untuk melengkapi data '
                'akademikmu.',
                style: TextStyle(color: warnaMuted, height: 1.5),
              ),
            ],
          ),
        ),

        const SizedBox(height: 24),

        if (_error != null) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF48252F),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF6B3340)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.error_outline,
                  color: Color(0xFFF87171),
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _error!,
                    style: const TextStyle(
                      color: Color(0xFFFFC9C9),
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _label('Nama lengkap'),
              TextFormField(
                controller: namaController,
                enabled: !_memuat,
                textInputAction: TextInputAction.next,
                textCapitalization: TextCapitalization.words,
                onChanged: (_) => _hapusError(),
                decoration: _dekorasi(
                  'Nama sesuai data akademik',
                  Icons.person_outline,
                ),
                validator: (value) {
                  final nama = (value ?? '').trim();
                  if (nama.isEmpty) return 'Nama lengkap wajib diisi';
                  if (nama.length < 2) return 'Nama minimal 2 karakter';
                  if (nama.length > 100) return 'Nama maksimal 100 karakter';
                  return null;
                },
              ),

              const SizedBox(height: 16),

              _label('Email'),
              TextFormField(
                controller: emailController,
                enabled: !_memuat,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autocorrect: false,
                onChanged: (_) => _hapusError(),
                decoration: _dekorasi('nama@unira.ac.id', Icons.email_outlined),
                validator: (value) {
                  final email = (value ?? '').trim();
                  if (email.isEmpty) return 'Email wajib diisi';
                  if (email.length > 100) return 'Email maksimal 100 karakter';
                  if (!RegExp(_regexEmail).hasMatch(email)) {
                    return 'Format email tidak valid';
                  }
                  return null;
                },
              ),

              const SizedBox(height: 16),

              _label('Password'),
              TextFormField(
                controller: passwordController,
                enabled: !_memuat,
                obscureText: _sembunyikanPassword,
                textInputAction: TextInputAction.next,
                onChanged: (_) => _hapusError(),
                decoration: _dekorasi('Minimal 8 karakter', Icons.lock_outline)
                    .copyWith(
                      suffixIcon: IconButton(
                        tooltip: _sembunyikanPassword
                            ? 'Tampilkan password'
                            : 'Sembunyikan password',
                        icon: Icon(
                          _sembunyikanPassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                        ),
                        onPressed: () {
                          setState(() {
                            _sembunyikanPassword = !_sembunyikanPassword;
                          });
                        },
                      ),
                    ),
                validator: (value) {
                  final password = value ?? '';
                  if (password.isEmpty) return 'Password wajib diisi';
                  if (password.length < 8) {
                    return 'Password minimal 8 karakter';
                  }
                  if (password.trim().isEmpty) {
                    return 'Password tidak boleh hanya berisi spasi';
                  }
                  return null;
                },
              ),

              const SizedBox(height: 16),

              _label('Konfirmasi password'),
              TextFormField(
                controller: konfirmasiController,
                enabled: !_memuat,
                obscureText: _sembunyikanPassword,
                textInputAction: TextInputAction.done,
                onChanged: (_) => _hapusError(),
                onFieldSubmitted: (_) {
                  if (!_memuat) _daftar();
                },
                decoration: _dekorasi('Ulangi password', Icons.lock_outline),
                validator: (value) {
                  final konfirmasi = value ?? '';
                  if (konfirmasi.isEmpty) {
                    return 'Konfirmasi password wajib diisi';
                  }
                  if (konfirmasi != passwordController.text) {
                    return 'Konfirmasi password tidak sama';
                  }
                  return null;
                },
              ),

              const SizedBox(height: 12),

              const Text(
                'Pendaftaran hanya membuat akun mahasiswa. NIM dan program '
                'studi dilengkapi Tendik setelah akun disetujui.',
                style: TextStyle(color: warnaMuted, fontSize: 12, height: 1.5),
              ),

              const SizedBox(height: 22),

              SizedBox(
                width: double.infinity,
                height: 54,
                child: FilledButton(
                  onPressed: _memuat ? null : _daftar,
                  style: FilledButton.styleFrom(
                    backgroundColor: warnaPrimary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: _memuat
                      ? const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            ),
                            SizedBox(width: 12),
                            Text(
                              'Mendaftarkan...',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        )
                      : const Text(
                          'Daftar sebagai mahasiswa',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 6),

        Center(
          child: TextButton(
            onPressed: _memuat ? null : _kembaliKeLogin,
            style: TextButton.styleFrom(foregroundColor: warnaAccent),
            child: const Text('Sudah punya akun? Masuk di sini'),
          ),
        ),
      ],
    );
  }

  Widget _bangunSukses(String email) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: const Color(0xFFFBBF24).withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: const Color(0xFFFBBF24).withValues(alpha: 0.35),
            ),
          ),
          child: const Icon(
            Icons.schedule_outlined,
            color: Color(0xFFFBBF24),
            size: 30,
          ),
        ),
        const SizedBox(height: 18),
        const Text(
          'Pendaftaran diterima',
          style: TextStyle(
            color: warnaAccent,
            fontSize: 12,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.5,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Menunggu verifikasi Tendik',
          style: TextStyle(
            color: Colors.white,
            fontSize: 26,
            fontWeight: FontWeight.bold,
            height: 1.25,
          ),
        ),
        const SizedBox(height: 12),
        Text.rich(
          TextSpan(
            text: 'Akun ',
            style: const TextStyle(color: warnaMuted, height: 1.6),
            children: [
              TextSpan(
                text: email,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const TextSpan(
                text:
                    ' sudah dibuat. Kamu belum bisa masuk sampai Tendik '
                    'menyetujui pendaftaran ini.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Apa selanjutnya?',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              _langkah(
                '1',
                'Tendik memeriksa data akun dan mencocokkan NIM serta '
                    'program studi.',
              ),
              _langkah(
                '2',
                'Setelah disetujui, akun berubah menjadi aktif dan kamu '
                    'dapat masuk.',
              ),
              _langkah(
                '3',
                'Jika ditolak, alasan penolakan akan tampil saat kamu '
                    'mencoba masuk.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: FilledButton.icon(
            onPressed: _kembaliKeLogin,
            style: FilledButton.styleFrom(
              backgroundColor: warnaPrimary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            icon: const Icon(Icons.login),
            label: const Text(
              'Kembali ke Login',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Center(
          child: TextButton(
            onPressed: _kembaliKeLogin,
            style: TextButton.styleFrom(foregroundColor: warnaAccent),
            child: const Text('Masuk dengan akun lain'),
          ),
        ),
      ],
    );
  }

  Widget _langkah(String nomor, String teks) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: warnaPrimary.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: Text(
              nomor,
              style: const TextStyle(
                color: warnaAccent,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              teks,
              style: const TextStyle(
                color: warnaMuted,
                fontSize: 12,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _label(String teks) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(teks, style: const TextStyle(color: Colors.white)),
    );
  }

  InputDecoration _dekorasi(String hint, IconData icon) {
    return InputDecoration(
      hintText: hint,
      prefixIcon: Icon(icon),
      filled: true,
      fillColor: const Color(0xFF171A30),
      errorStyle: const TextStyle(color: Color(0xFFF87171)),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
    );
  }
}

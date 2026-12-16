import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:http_parser/http_parser.dart';

import '../models/peminatan.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../utils/format.dart';
import '../widgets/dashboard_ui.dart';
import 'peminatan_page.dart';

/// Halaman profil akun yang dipakai semua peran.
///
/// Menampilkan data akun, foto profil, dan (khusus mahasiswa) data akademik
/// dari endpoint peminatan. Foto profil diunggah ke `POST /api/users/avatar`
/// dan dihapus melalui `DELETE /api/users/avatar`.
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key, required this.auth, required this.onLogout});

  final AuthService auth;
  final Future<void> Function() onLogout;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  static const maxFoto = 2 * 1024 * 1024;

  PeminatanSaya? akademik;
  bool memuatAkademik = false;
  String? errorAkademik;

  bool mengunggahFoto = false;
  bool menghapusFoto = false;
  bool menyegarkan = false;

  @override
  void initState() {
    super.initState();
    if (widget.auth.role == 'mahasiswa') {
      memuatAkademik = true;
      _muatAkademik();
    }
  }

  String _pesan(Object e) =>
      e is ApiException ? e.message : ApiService.pesanRamah(e);

  void _snack(String pesan, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(pesan),
        backgroundColor: error ? const Color(0xFFB34040) : Colors.green,
      ),
    );
  }

  Future<void> _tanganiUnauthorized(UnauthorizedException e) async {
    await widget.onLogout();
    if (!mounted) return;
    _snack(e.message, error: true);
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Future<void> _muatAkademik() async {
    final token = widget.auth.token;
    if (token == null) {
      if (mounted) {
        setState(() {
          memuatAkademik = false;
          errorAkademik = 'Sesi kamu sudah berakhir. Silakan masuk kembali.';
        });
      }
      return;
    }

    if (mounted) {
      setState(() {
        memuatAkademik = true;
        errorAkademik = null;
      });
    }

    try {
      final hasil = await ApiService.getPeminatanSaya(token: token);
      if (!mounted) return;
      setState(() {
        akademik = hasil;
        memuatAkademik = false;
      });
    } on UnauthorizedException catch (e) {
      await _tanganiUnauthorized(e);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        errorAkademik = _pesan(e);
        memuatAkademik = false;
      });
    }
  }

  Future<void> _segarkan() async {
    final token = widget.auth.token;
    if (token == null || menyegarkan) return;

    setState(() => menyegarkan = true);
    try {
      final user = await ApiService.me(token: token);
      await widget.auth.updateUser(user);
      if (widget.auth.role == 'mahasiswa') await _muatAkademik();
      _snack('Profil berhasil diperbarui dari server.');
    } on UnauthorizedException catch (e) {
      await _tanganiUnauthorized(e);
    } catch (e) {
      _snack(_pesan(e), error: true);
    } finally {
      if (mounted) setState(() => menyegarkan = false);
    }
  }

  MediaType? _mediaType(String name) {
    final ext = name.toLowerCase().split('.').last;
    switch (ext) {
      case 'jpg':
      case 'jpeg':
        return MediaType('image', 'jpeg');
      case 'png':
        return MediaType('image', 'png');
      case 'webp':
        return MediaType('image', 'webp');
      default:
        return null;
    }
  }

  Future<void> _pilihDanUnggahFoto() async {
    if (mengunggahFoto || menghapusFoto) return;

    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp'],
    );
    if (file == null) return;

    final tipe = _mediaType(file.name);
    if (file.path == null) {
      _snack('Berkas tidak dapat diakses dari perangkat.', error: true);
      return;
    }
    if (tipe == null) {
      _snack('Foto harus berupa JPG, PNG, atau WEBP.', error: true);
      return;
    }

    final ukuran = await file.length();
    if (ukuran == null || ukuran <= 0) {
      _snack('Ukuran foto tidak dapat dibaca.', error: true);
      return;
    }
    if (ukuran > maxFoto) {
      _snack('Ukuran foto maksimal 2 MB.', error: true);
      return;
    }

    final token = widget.auth.token;
    if (token == null) {
      _snack('Sesi kamu sudah berakhir. Silakan masuk kembali.', error: true);
      return;
    }

    setState(() => mengunggahFoto = true);
    try {
      final url = await ApiService.uploadAvatar(
        token: token,
        filePath: file.path!,
        fileName: file.name,
        contentType: tipe,
      );
      if (!mounted) return;

      final user = Map<String, dynamic>.from(widget.auth.user ?? {});
      user['avatarUrl'] = url ?? '';
      await widget.auth.updateUser(user);
      if (!mounted) return;
      _snack('Foto profil berhasil diperbarui.');
    } on UnauthorizedException catch (e) {
      await _tanganiUnauthorized(e);
    } catch (e) {
      _snack(_pesan(e), error: true);
    } finally {
      if (mounted) setState(() => mengunggahFoto = false);
    }
  }

  Future<void> _hapusFoto() async {
    if (mengunggahFoto || menghapusFoto) return;

    final yakin = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: warnaCard,
        title: const Text('Hapus foto profil?'),
        content: const Text(
          'Foto profil akan dihapus dan inisial nama akan ditampilkan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFB34040),
            ),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (yakin != true || !mounted) return;

    final token = widget.auth.token;
    if (token == null) {
      _snack('Sesi kamu sudah berakhir. Silakan masuk kembali.', error: true);
      return;
    }

    setState(() => menghapusFoto = true);
    try {
      await ApiService.removeAvatar(token: token);
      if (!mounted) return;

      final user = Map<String, dynamic>.from(widget.auth.user ?? {});
      user['avatarUrl'] = null;
      await widget.auth.updateUser(user);
      if (!mounted) return;
      _snack('Foto profil berhasil dihapus.');
    } on UnauthorizedException catch (e) {
      await _tanganiUnauthorized(e);
    } catch (e) {
      _snack(_pesan(e), error: true);
    } finally {
      if (mounted) setState(() => menghapusFoto = false);
    }
  }

  Future<void> _keluar() async {
    final yakin = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: warnaCard,
        title: const Text('Keluar dari akun?'),
        content: const Text(
          'Kamu perlu masuk kembali untuk mengakses dashboard.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: warnaPrimary),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );

    if (yakin != true || !mounted) return;
    await widget.onLogout();
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  String _angkatanDariNim(String nim) {
    final nilai = nim.trim();
    final penuh = RegExp(r'^(20\d{2})').firstMatch(nilai);
    if (penuh != null) return penuh.group(1)!;
    final pendek = RegExp(r'^(\d{2})').firstMatch(nilai);
    if (pendek != null) return '20${pendek.group(1)}';
    return '—';
  }

  /// Membuka halaman pemilihan peminatan untuk mahasiswa.
  Future<void> _bukaPeminatan() async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (context) => const PeminatanPage()));
    if (!mounted) return;
    await _muatAkademik();
  }

  /// Dialog edit profil lokal (nama, telepon, bio). Backend tidak memiliki
  /// endpoint untuk field ini sehingga penyimpanan mengikuti web: hanya di
  /// perangkat pengguna.
  Future<void> _editProfilLokal() async {
    final auth = widget.auth;
    final identityLocked = auth.identityLocked;
    final nama = TextEditingController(text: auth.nama);
    final telepon = TextEditingController(text: auth.telepon);
    final bio = TextEditingController(text: auth.bio);

    final simpan = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: warnaCard,
        title: const Text('Edit profil'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nama,
                enabled: !identityLocked,
                decoration: InputDecoration(
                  labelText: 'Nama lengkap',
                  prefixIcon: const Icon(Icons.person_outline),
                  helperText: identityLocked
                      ? 'Nama mengikuti identitas SIMAT dan tidak dapat diubah.'
                      : null,
                  helperMaxLines: 2,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: telepon,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Telepon',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: bio,
                maxLines: 3,
                maxLength: 200,
                decoration: const InputDecoration(
                  labelText: 'Bio singkat',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                identityLocked
                    ? 'Telepon dan bio disimpan di perangkat ini. Nama, NIM, '
                          'dan program studi mengikuti identitas SIMAT.'
                    : 'Nama, telepon, dan bio disimpan di perangkat ini saja.',
                style: const TextStyle(
                  color: warnaMuted,
                  fontSize: 11,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () {
              if (!identityLocked && nama.text.trim().length < 2) return;
              Navigator.pop(context, true);
            },
            style: FilledButton.styleFrom(backgroundColor: warnaPrimary),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );

    if (simpan == true && mounted) {
      await auth.updateLocalProfile(
        nama: nama.text,
        telepon: telepon.text,
        bio: bio.text,
      );
      if (!mounted) return;
      _snack(
        identityLocked
            ? 'Telepon dan bio diperbarui. Nama mengikuti identitas SIMAT.'
            : 'Profil lokal berhasil diperbarui.',
      );
    }

    nama.dispose();
    telepon.dispose();
    bio.dispose();
  }

  List<String> _kemampuanRole(String role) {
    switch (role) {
      case 'mahasiswa':
        return const [
          'Mengajukan dan memantau skripsi',
          'Memilih peminatan BI atau SA',
          'Menelusuri katalog dan mengunduh PDF',
        ];
      case 'kaprodi':
        return const [
          'Memverifikasi pengajuan skripsi',
          'Melihat pemetaan peminatan',
          'Menelusuri seluruh repository',
        ];
      case 'tendik':
        return const [
          'Mengelola data akademik mahasiswa',
          'Memverifikasi pendaftaran akun',
          'Memantau seluruh repository',
        ];
      default:
        return const ['Melihat repository publik'];
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: warnaBg,
      appBar: AppBar(
        backgroundColor: warnaCard,
        foregroundColor: Colors.white,
        title: const Text('Profil Saya'),
        actions: [
          IconButton(
            tooltip: 'Muat ulang profil',
            onPressed: menyegarkan ? null : _segarkan,
            icon: menyegarkan
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: widget.auth,
        builder: (context, _) {
          return RefreshIndicator(
            onRefresh: _segarkan,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(20),
              children: [
                _kartuIdentitas(),
                const SizedBox(height: 20),
                const SectionTitle(
                  title: 'Informasi akun',
                  subtitle: 'Data akun yang tersimpan di server.',
                ),
                _kartuAkun(),
                const SizedBox(height: 20),
                const SectionTitle(
                  title: 'Keamanan akun',
                  subtitle: 'Status sesi dan metode autentikasi.',
                ),
                _kartuKeamanan(),
                const SizedBox(height: 20),
                const SectionTitle(
                  title: 'Hak akses',
                  subtitle: 'Kemampuan akun sesuai peranmu.',
                ),
                _kartuKemampuan(),
                if (widget.auth.role == 'mahasiswa') ...[
                  const SizedBox(height: 20),
                  const SectionTitle(
                    title: 'Data akademik',
                    subtitle: 'Data resmi dari program studi.',
                  ),
                  _kartuAkademik(),
                ],
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _keluar,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFFFA0A0),
                      side: const BorderSide(color: Color(0xFF6B3A4A)),
                      padding: const EdgeInsets.all(16),
                    ),
                    icon: const Icon(Icons.logout),
                    label: const Text('Keluar dari akun'),
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _kartuIdentitas() {
    final auth = widget.auth;
    final avatar = ApiService.assetUrl(auth.avatarUrl);
    final nama = auth.nama.isEmpty ? 'Pengguna' : auth.nama;
    final sibuk = mengunggahFoto || menghapusFoto;

    return AppCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              CircleAvatar(
                radius: 44,
                backgroundColor: const Color(0xFF49358A),
                backgroundImage: avatar.isEmpty ? null : NetworkImage(avatar),
                child: avatar.isEmpty
                    ? Text(
                        inisialDari(nama),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                        ),
                      )
                    : null,
              ),
              Positioned(
                right: -2,
                bottom: -2,
                child: Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: warnaPrimary,
                    shape: BoxShape.circle,
                    border: Border.all(color: warnaCard, width: 2),
                  ),
                  child: const Icon(
                    Icons.camera_alt_outlined,
                    color: Colors.white,
                    size: 15,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            nama,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            auth.email,
            textAlign: TextAlign.center,
            style: const TextStyle(color: warnaMuted, fontSize: 13),
          ),
          if (auth.role == 'mahasiswa' &&
              (auth.nim.isNotEmpty || auth.programStudi.isNotEmpty)) ...[
            const SizedBox(height: 6),
            Text(
              [
                if (auth.nim.isNotEmpty) 'NIM ${auth.nim}',
                if (auth.programStudi.isNotEmpty) auth.programStudi,
              ].join(' • '),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFFE6E7F5),
                fontSize: 12,
                height: 1.5,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              StatusBadge(
                label: labelRole(auth.role).toUpperCase(),
                color: warnaAccent,
              ),
              if (auth.isSimat)
                StatusBadge(
                  label: auth.simatMode == 'mock'
                      ? 'MODE SIMULASI SIMAT'
                      : 'TERVERIFIKASI SIMAT UNIRA',
                  color: auth.simatMode == 'mock'
                      ? const Color(0xFFFBBF24)
                      : warnaSa,
                ),
            ],
          ),
          if (auth.bio.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              auth.bio,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFFE6E7F5),
                fontSize: 12,
                height: 1.5,
              ),
            ),
          ],
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: _editProfilLokal,
            icon: const Icon(Icons.edit_outlined, size: 16),
            label: const Text('Edit profil'),
          ),
          const SizedBox(height: 14),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: sibuk ? null : _pilihDanUnggahFoto,
                style: FilledButton.styleFrom(backgroundColor: warnaPrimary),
                icon: mengunggahFoto
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.upload_outlined, size: 18),
                label: Text(mengunggahFoto ? 'Mengunggah...' : 'Unggah foto'),
              ),
              if (avatar.isNotEmpty)
                OutlinedButton.icon(
                  onPressed: sibuk ? null : _hapusFoto,
                  icon: menghapusFoto
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.delete_outline, size: 18),
                  label: Text(menghapusFoto ? 'Menghapus...' : 'Hapus foto'),
                ),
            ],
          ),
          if (avatar.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Text(
              'Foto maksimal 2 MB (JPG, PNG, atau WEBP).',
              textAlign: TextAlign.center,
              style: TextStyle(color: warnaMuted, fontSize: 11),
            ),
          ],
        ],
      ),
    );
  }

  Widget _kartuAkun() {
    final auth = widget.auth;
    final dibuat = DateTime.tryParse(auth.user?['createdAt']?.toString() ?? '');
    final isSimat = auth.isSimat;
    final accountEmail = auth.accountEmail;
    final emailBerbeda =
        accountEmail.isNotEmpty &&
        accountEmail.toLowerCase() != auth.email.toLowerCase();

    return AppCard(
      child: Column(
        children: [
          InfoRow(
            icon: Icons.person_outline,
            label: 'Nama lengkap',
            value: auth.nama.isEmpty ? '—' : auth.nama,
          ),
          InfoRow(
            icon: Icons.email_outlined,
            label: isSimat ? 'Email SIMAT' : 'Email',
            value: auth.email,
          ),
          if (isSimat && emailBerbeda)
            InfoRow(
              icon: Icons.alternate_email,
              label: 'Email akun Repository',
              value: accountEmail,
            ),
          InfoRow(
            icon: Icons.badge_outlined,
            label: 'Peran',
            value: labelRole(auth.role),
          ),
          InfoRow(
            icon: Icons.shield_outlined,
            label: 'Metode login',
            value: isSimat ? 'SIMAT UNIRA' : 'Akun lokal Repository',
            valueColor: isSimat ? warnaSa : null,
          ),
          InfoRow(
            icon: Icons.phone_outlined,
            label: 'Telepon',
            value: auth.telepon.isEmpty ? '—' : auth.telepon,
          ),
          InfoRow(
            icon: Icons.notes_outlined,
            label: 'Bio',
            value: auth.bio.isEmpty ? '—' : auth.bio,
          ),
          InfoRow(
            icon: Icons.calendar_today_outlined,
            label: 'Terdaftar',
            value: formatTanggal(dibuat),
          ),
        ],
      ),
    );
  }

  Widget _kartuKeamanan() {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.lock_outline, color: warnaSa, size: 18),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Sesi aktif',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (widget.auth.isLoggedIn)
                const StatusBadge(label: 'TERHUBUNG', color: Color(0xFF4ADE80)),
            ],
          ),
          const SizedBox(height: 12),
          InfoRow(
            icon: Icons.vpn_key_outlined,
            label: 'Metode autentikasi',
            value: widget.auth.isSimat
                ? 'SIMAT UNIRA → JWT Repository'
                : 'Bearer token (JWT)',
          ),
          const InfoRow(
            icon: Icons.lock_reset_outlined,
            label: 'Kata sandi',
            value: 'Belum tersedia lewat aplikasi',
            valueColor: Color(0xFFFBBF24),
          ),
          if (widget.auth.isSimat) ...[
            const SizedBox(height: 4),
            const Text(
              'Password dan token SIMAT tidak disimpan di perangkat. '
              'Aplikasi hanya menyimpan JWT Repository di penyimpanan aman.',
              style: TextStyle(color: warnaMuted, fontSize: 11, height: 1.5),
            ),
          ],
          const SizedBox(height: 4),
          const Text(
            'Sistem mengeluarkan kamu otomatis saat token kedaluwarsa. '
            'Untuk mengganti kata sandi, hubungi pengelola sistem.',
            style: TextStyle(color: warnaMuted, fontSize: 11, height: 1.5),
          ),
        ],
      ),
    );
  }

  Widget _kartuKemampuan() {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: _kemampuanRole(widget.auth.role)
            .map(
              (item) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.check_circle_outline,
                      color: warnaSa,
                      size: 16,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        item,
                        style: const TextStyle(
                          color: Color(0xFFE6E7F5),
                          fontSize: 12,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  Widget _kartuAkademik() {
    final auth = widget.auth;
    final isSimat = auth.isSimat;
    final data = akademik;

    if (!isSimat && memuatAkademik) {
      return const AppCard(
        child: LoadingState(label: 'Memuat data akademik...'),
      );
    }

    if (!isSimat && errorAkademik != null) {
      final pesan = errorAkademik!;
      if (pesan.toLowerCase().contains('data akademik') ||
          pesan.toLowerCase().contains('hubungi tendik')) {
        return InfoBanner(
          text: pesan,
          icon: Icons.person_off_outlined,
          color: const Color(0xFFFBBF24),
        );
      }
      return AppCard(
        child: Column(
          children: [
            Text(
              pesan,
              textAlign: TextAlign.center,
              style: const TextStyle(color: warnaMuted, height: 1.5),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: _muatAkademik,
              child: const Text('Coba lagi'),
            ),
          ],
        ),
      );
    }

    final nim = auth.nim.isNotEmpty ? auth.nim : (data?.nim ?? '');
    final programStudi = auth.programStudi.isNotEmpty
        ? auth.programStudi
        : (data?.programStudi ?? '');
    final angkatan = auth.angkatan.isNotEmpty
        ? auth.angkatan
        : (nim.isNotEmpty ? _angkatanDariNim(nim) : '—');
    final statusAkademik = auth.statusAkademik;
    final sudahMemilih = data?.sudahMemilih ?? false;
    final labelPeminatan =
        data?.label ??
        (isSimat && memuatAkademik ? 'Memuat...' : 'Belum tersedia');

    if (nim.isEmpty && programStudi.isEmpty && data == null) {
      return const AppCard(
        child: Text(
          'Data akademik belum tersedia. Hubungi Tendik untuk melengkapi '
          'NIM dan program studi.',
          style: TextStyle(color: warnaMuted, height: 1.5),
        ),
      );
    }

    return AppCard(
      child: Column(
        children: [
          InfoRow(
            icon: Icons.badge_outlined,
            label: 'NIM',
            value: nim.isEmpty ? 'Belum tersedia' : nim,
          ),
          InfoRow(
            icon: Icons.school_outlined,
            label: 'Program Studi',
            value: programStudi.isEmpty ? 'Belum tersedia' : programStudi,
          ),
          InfoRow(
            icon: Icons.calendar_month_outlined,
            label: 'Angkatan',
            value: angkatan,
          ),
          if (auth.role == 'mahasiswa' &&
              (isSimat || statusAkademik.isNotEmpty))
            InfoRow(
              icon: Icons.verified_outlined,
              label: 'Status akademik',
              value: statusAkademik.isEmpty ? 'Belum tersedia' : statusAkademik,
            ),
          InfoRow(
            icon: Icons.category_outlined,
            label: 'Peminatan',
            value: labelPeminatan,
            valueColor: data == null
                ? warnaMuted
                : sudahMemilih
                ? warnaAccent
                : const Color(0xFFFBBF24),
          ),
          if (data != null) ...[
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _bukaPeminatan,
                icon: Icon(
                  sudahMemilih ? Icons.visibility_outlined : Icons.touch_app,
                  size: 18,
                ),
                label: Text(
                  sudahMemilih
                      ? 'Lihat / ubah peminatan'
                      : 'Pilih peminatan sekarang',
                ),
              ),
            ),
          ],
          if (isSimat) ...[
            const SizedBox(height: 4),
            const Text(
              'Nama, NIM, program studi, dan status akademik berasal dari '
              'identitas SIMAT yang terverifikasi. Peminatan riset tetap '
              'bersumber dari database Repository.',
              style: TextStyle(color: warnaMuted, fontSize: 11, height: 1.5),
            ),
            if (errorAkademik != null) ...[
              const SizedBox(height: 8),
              InfoBanner(
                text: 'Peminatan belum dapat dimuat: $errorAkademik',
                icon: Icons.info_outline,
                color: const Color(0xFFFBBF24),
              ),
            ],
          ],
          if (!isSimat && nim.isEmpty && programStudi.isEmpty) ...[
            const SizedBox(height: 8),
            const InfoBanner(
              text:
                  'Data NIM dan program studi belum dilengkapi Tendik. '
                  'Hubungi Tendik agar data akademikmu muncul di sini.',
              icon: Icons.person_off_outlined,
              color: Color(0xFFFBBF24),
            ),
          ],
        ],
      ),
    );
  }
}

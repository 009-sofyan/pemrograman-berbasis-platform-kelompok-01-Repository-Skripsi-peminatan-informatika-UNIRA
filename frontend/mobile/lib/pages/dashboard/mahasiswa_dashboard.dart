import 'package:flutter/material.dart';

import '../../models/dashboard.dart';
import '../../models/peminatan.dart';
import '../../models/skripsi.dart';
import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import '../../utils/format.dart';
import '../../widgets/dashboard_ui.dart';
import '../daftar_skripsi_page.dart';
import '../peminatan_page.dart';
import '../pemetaan_page.dart';
import '../skripsi_saya_page.dart';

class MahasiswaDashboard extends StatefulWidget {
  const MahasiswaDashboard({
    super.key,
    required this.auth,
    required this.onLogout,
    this.onKatalog,
  });

  final AuthService auth;
  final Future<void> Function() onLogout;
  final VoidCallback? onKatalog;

  @override
  State<MahasiswaDashboard> createState() => _MahasiswaDashboardState();
}

class _MahasiswaDashboardState extends State<MahasiswaDashboard> {
  DashboardData? dashboard;
  bool memuatDashboard = true;
  String? errorDashboard;

  Skripsi? skripsi;
  bool memuatSkripsi = true;
  String? errorSkripsi;

  PeminatanSaya? peminatan;
  bool memuatPeminatan = true;
  String? errorPeminatan;

  @override
  void initState() {
    super.initState();
    muatSemua();
  }

  Future<void> muatSemua() async {
    await Future.wait([
      muatDashboard(),
      muatSkripsi(),
      muatPeminatan(),
    ]);
  }

  Future<void> muatDashboard() async {
    final token = widget.auth.token;
    if (token == null) return;
    setState(() {
      memuatDashboard = true;
      errorDashboard = null;
    });
    try {
      final hasil = await ApiService.getDashboard(token: token);
      if (!mounted) return;
      setState(() {
        dashboard = hasil;
        memuatDashboard = false;
      });
    } on UnauthorizedException {
      await widget.auth.logout();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        errorDashboard =
            e is ApiException ? e.message : ApiService.pesanRamah(e);
        memuatDashboard = false;
      });
    }
  }

  Future<void> muatSkripsi() async {
    final token = widget.auth.token;
    if (token == null) return;
    setState(() {
      memuatSkripsi = true;
      errorSkripsi = null;
    });
    try {
      final hasil = await ApiService.getMySkripsi(token: token);
      if (!mounted) return;
      setState(() {
        skripsi = hasil;
        memuatSkripsi = false;
      });
    } on UnauthorizedException {
      await widget.auth.logout();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        errorSkripsi =
            e is ApiException ? e.message : ApiService.pesanRamah(e);
        memuatSkripsi = false;
      });
    }
  }

  Future<void> muatPeminatan() async {
    final token = widget.auth.token;
    if (token == null) return;
    setState(() {
      memuatPeminatan = true;
      errorPeminatan = null;
    });
    try {
      final hasil = await ApiService.getPeminatanSaya(token: token);
      if (!mounted) return;
      setState(() {
        peminatan = hasil;
        memuatPeminatan = false;
      });
    } on UnauthorizedException {
      await widget.auth.logout();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        errorPeminatan =
            e is ApiException ? e.message : ApiService.pesanRamah(e);
        memuatPeminatan = false;
      });
    }
  }

  Future<void> bukaSkripsi() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const SkripsiSayaPage()),
    );
    if (mounted) await muatSemua();
  }

  Future<void> bukaPeminatan() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const PeminatanPage()),
    );
    if (mounted) await muatSemua();
  }

  Future<void> bukaDaftarSkripsi({String? status}) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => DaftarSkripsiPage(initialStatus: status),
      ),
    );
    if (mounted) await muatDashboard();
  }

  Future<void> bukaPemetaan() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const PemetaanPage()),
    );
    if (mounted) await muatDashboard();
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: muatSemua,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        children: [
          ProfilHeader(auth: widget.auth, onLogout: widget.onLogout),
          const SizedBox(height: 20),
          SectionTitle(
            title: 'Halo, ${widget.auth.nama.split(' ').first}!',
            subtitle: 'Pantau pengajuan dan data akademikmu di satu tempat.',
          ),
          _kartuStatus(),
          const SizedBox(height: 24),
          const SectionTitle(
            title: 'Akses cepat',
            subtitle: 'Langkah utama untuk menyelesaikan skripsi.',
          ),
          StatGrid(
            children: [
              _aksiTile(
                icon: Icons.assignment_outlined,
                label: 'Pengajuan',
                caption: 'Buat, unggah, revisi',
                color: warnaPrimary,
                onTap: bukaSkripsi,
              ),
              _aksiTile(
                icon: Icons.category_outlined,
                label: 'Peminatan',
                caption: peminatan?.label ?? 'Lihat pilihan',
                color: warnaAccent,
                onTap: bukaPeminatan,
              ),
              _aksiTile(
                icon: Icons.menu_book_outlined,
                label: 'Katalog',
                caption: 'Telusuri referensi',
                color: warnaSa,
                onTap: widget.onKatalog,
              ),
            ],
          ),
          const SizedBox(height: 24),
          const SectionTitle(
            title: 'Data akademik',
            subtitle: 'Data resmi dari program studi.',
          ),
          _kartuAkademik(),
          const SizedBox(height: 24),
          SectionTitle(
            title: 'Ringkasan repository',
            subtitle: 'Gambaran umum seluruh skripsi Informatika.',
            actionLabel: 'Lihat semua',
            onAction: () => bukaDaftarSkripsi(),
          ),
          _ringkasanRepository(),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _aksiTile({
    required IconData icon,
    required String label,
    required String caption,
    required Color color,
    VoidCallback? onTap,
  }) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(height: 12),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            caption,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: warnaMuted, fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _kartuStatus() {
    if (memuatSkripsi) {
      return const AppCard(child: LoadingState(label: 'Memuat pengajuan...'));
    }
    if (errorSkripsi != null) {
      return ErrorState(message: errorSkripsi!, onRetry: muatSkripsi);
    }

    final s = skripsi;
    if (s == null) {
      return EmptyState(
        title: 'Belum ada pengajuan skripsi',
        message: 'Mulai dengan membuat judul, mengunggah PDF, lalu ajukan '
            'untuk diverifikasi Kaprodi.',
        icon: Icons.assignment_outlined,
        actionLabel: 'Buat Pengajuan',
        onAction: bukaSkripsi,
      );
    }

    final warna = warnaStatusSkripsi(s.status);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StatusSkripsiBadge(status: s.status),
              const Spacer(),
              Text(
                'Tahun ${s.tahun}',
                style: const TextStyle(color: warnaMuted, fontSize: 11),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            s.judul,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.bold,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            [
              if (s.peminatan.isNotEmpty) s.peminatan,
              if (s.submittedAt != null)
                'Diajukan ${formatTanggal(s.submittedAt)}',
            ].where((item) => item.isNotEmpty).join(' • '),
            style: const TextStyle(color: warnaMuted, fontSize: 12),
          ),
          if ((s.rejectReason ?? '').isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF48252F),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                s.rejectReason!,
                style: const TextStyle(
                  color: Color(0xFFFFC9C9),
                  fontSize: 12,
                  height: 1.5,
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: bukaSkripsi,
                  style: FilledButton.styleFrom(
                    backgroundColor: warna.withValues(alpha: 0.18),
                    foregroundColor: warna,
                  ),
                  icon: const Icon(Icons.arrow_forward, size: 18),
                  label: Text(s.status == 'draft'
                      ? 'Lengkapi Draft'
                      : s.status == 'ditolak'
                          ? 'Perbaiki Pengajuan'
                          : 'Lihat Pengajuan'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _kartuAkademik() {
    if (memuatPeminatan) {
      return const AppCard(child: LoadingState(label: 'Memuat data akademik...'));
    }
    if (errorPeminatan != null) {
      final pesan = errorPeminatan!;
      if (pesan.toLowerCase().contains('data akademik') ||
          pesan.toLowerCase().contains('hubungi tendik')) {
        return InfoBanner(
          text: pesan,
          icon: Icons.person_off_outlined,
          color: const Color(0xFFFBBF24),
        );
      }
      return ErrorState(message: pesan, onRetry: muatPeminatan);
    }
    final p = peminatan;
    if (p == null) {
      return const EmptyState(
        title: 'Data akademik belum tersedia',
        message: 'Hubungi Tendik untuk melengkapi NIM dan program studi.',
        icon: Icons.person_off_outlined,
      );
    }

    return AppCard(
      child: Column(
        children: [
          InfoRow(
            icon: Icons.badge_outlined,
            label: 'NIM',
            value: p.nim,
          ),
          InfoRow(
            icon: Icons.school_outlined,
            label: 'Program Studi',
            value: p.programStudi,
          ),
          InfoRow(
            icon: Icons.category_outlined,
            label: 'Peminatan',
            value: p.label,
            valueColor: p.sudahMemilih ? warnaAccent : const Color(0xFFFBBF24),
          ),
          const SizedBox(height: 2),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: bukaPeminatan,
              icon: Icon(
                p.sudahMemilih ? Icons.visibility_outlined : Icons.touch_app,
                size: 18,
              ),
              label: Text(
                p.sudahMemilih ? 'Lihat peminatan' : 'Pilih peminatan sekarang',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _ringkasanRepository() {
    if (memuatDashboard) {
      return const AppCard(child: LoadingState(label: 'Memuat statistik...'));
    }
    if (errorDashboard != null) {
      return ErrorState(message: errorDashboard!, onRetry: muatDashboard);
    }
    final d = dashboard;
    if (d == null) {
      return const EmptyState(
        title: 'Statistik belum tersedia',
        message: 'Coba muat ulang beberapa saat lagi.',
        icon: Icons.analytics_outlined,
      );
    }

    return Column(
      children: [
        StatGrid(
          children: [
            StatTile(
              label: 'Total skripsi',
              value: formatAngka(d.totalSkripsi),
              icon: Icons.menu_book_outlined,
              accent: warnaAccent,
              onTap: () => bukaDaftarSkripsi(),
            ),
            StatTile(
              label: 'Disetujui',
              value: formatAngka(d.totalDisetujui),
              icon: Icons.verified_outlined,
              accent: const Color(0xFF4ADE80),
              onTap: () => bukaDaftarSkripsi(status: 'disetujui'),
            ),
            StatTile(
              label: 'Total mahasiswa',
              value: formatAngka(d.totalMahasiswa),
              icon: Icons.groups_outlined,
              accent: warnaSa,
              onTap: bukaPemetaan,
            ),
          ],
        ),
        const SizedBox(height: 12),
        AppCard(
          child: Column(
            children: [
              MiniProgress(
                label: 'Disetujui',
                value: d.totalDisetujui,
                total: d.totalSkripsi,
                color: const Color(0xFF4ADE80),
                onTap: () => bukaDaftarSkripsi(status: 'disetujui'),
              ),
              MiniProgress(
                label: 'Diajukan',
                value: d.totalDiajukan,
                total: d.totalSkripsi,
                color: const Color(0xFF60A5FA),
                onTap: () => bukaDaftarSkripsi(status: 'diajukan'),
              ),
              MiniProgress(
                label: 'Draft',
                value: d.totalDraft,
                total: d.totalSkripsi,
                color: warnaAccent,
                onTap: () => bukaDaftarSkripsi(status: 'draft'),
              ),
              MiniProgress(
                label: 'Ditolak',
                value: d.totalDitolak,
                total: d.totalSkripsi,
                color: const Color(0xFFF87171),
                onTap: () => bukaDaftarSkripsi(status: 'ditolak'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

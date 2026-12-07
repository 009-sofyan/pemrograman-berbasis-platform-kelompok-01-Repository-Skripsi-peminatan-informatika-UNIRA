import 'package:flutter/material.dart';

import '../../models/dashboard.dart';
import '../../models/skripsi.dart';
import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import '../../utils/dialog_keputusan.dart';
import '../../utils/format.dart';
import '../../widgets/dashboard_ui.dart';
import '../../widgets/pemetaan_angkatan_section.dart';
import '../../widgets/pengajuan_card.dart';
import '../daftar_skripsi_page.dart';
import '../pemetaan_page.dart';
import '../persetujuan_page.dart';

class KaprodiDashboard extends StatefulWidget {
  const KaprodiDashboard({
    super.key,
    required this.auth,
    required this.onLogout,
  });

  final AuthService auth;
  final Future<void> Function() onLogout;

  @override
  State<KaprodiDashboard> createState() => _KaprodiDashboardState();
}

class _KaprodiDashboardState extends State<KaprodiDashboard> {
  DashboardData? dashboard;
  PemetaanData? pemetaan;
  List<Skripsi> pending = [];
  List<Skripsi> semua = [];

  bool memuatDashboard = true;
  bool memuatPemetaan = true;
  bool memuatPengajuan = true;
  String? errorDashboard;
  String? errorPemetaan;
  String? errorPengajuan;
  int? busyId;

  @override
  void initState() {
    super.initState();
    muatSemua();
  }

  Future<void> muatSemua() async {
    await Future.wait([muatDashboard(), muatPemetaan(), muatPengajuan()]);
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
        errorDashboard = e is ApiException
            ? e.message
            : ApiService.pesanRamah(e);
        memuatDashboard = false;
      });
    }
  }

  Future<void> muatPemetaan() async {
    setState(() {
      memuatPemetaan = true;
      errorPemetaan = null;
    });
    try {
      final hasil = await ApiService.getPemetaan(token: widget.auth.token);
      if (!mounted) return;
      setState(() {
        pemetaan = hasil;
        memuatPemetaan = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        errorPemetaan = e is ApiException
            ? e.message
            : ApiService.pesanRamah(e);
        memuatPemetaan = false;
      });
    }
  }

  Future<void> muatPengajuan() async {
    final token = widget.auth.token;
    if (token == null) return;
    setState(() {
      memuatPengajuan = true;
      errorPengajuan = null;
    });
    try {
      final hasil = await Future.wait([
        ApiService.getPendingApprovals(token: token),
        ApiService.getSkripsiList(token: token),
      ]);
      if (!mounted) return;
      setState(() {
        pending = hasil[0];
        semua = hasil[1];
        memuatPengajuan = false;
      });
    } on UnauthorizedException {
      await widget.auth.logout();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        errorPengajuan = e is ApiException
            ? e.message
            : ApiService.pesanRamah(e);
        memuatPengajuan = false;
      });
    }
  }

  Future<void> bukaPersetujuan({int tab = 0}) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => PersetujuanPage(initialTab: tab)),
    );
    if (mounted) await muatSemua();
  }

  Future<void> bukaPemetaan() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const PemetaanPage()),
    );
    if (mounted) await muatPemetaan();
  }

  Future<void> bukaDaftarSkripsi({String? status}) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => DaftarSkripsiPage(initialStatus: status),
      ),
    );
    if (mounted) await muatSemua();
  }

  Future<void> setujui(Skripsi item) async {
    if (busyId != null) return;
    final yakin = await konfirmasiAksi(
      context,
      title: 'Setujui pengajuan?',
      message: 'Pengajuan "${item.judul}" akan tampil di katalog publik.',
      confirmLabel: 'Ya, setujui',
    );
    if (!yakin || !mounted) return;

    await _jalankan(
      item.id,
      () => ApiService.approveSkripsi(id: item.id, token: widget.auth.token!),
      'Pengajuan berhasil disetujui.',
    );
  }

  Future<void> tolak(Skripsi item) async {
    if (busyId != null) return;
    final hasil = await dialogTolakSkripsi(context, judul: item.judul);
    if (!hasil.confirmed || !mounted) return;

    await _jalankan(
      item.id,
      () => ApiService.rejectSkripsi(
        id: item.id,
        token: widget.auth.token!,
        alasan: hasil.alasan,
      ),
      'Pengajuan berhasil ditolak.',
    );
  }

  Future<void> _jalankan(
    int id,
    Future<void> Function() aksi,
    String sukses,
  ) async {
    setState(() => busyId = id);
    try {
      await aksi();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(sukses), backgroundColor: Colors.green),
      );
      await muatSemua();
    } on UnauthorizedException catch (e) {
      await widget.auth.logout();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: const Color(0xFFB34040),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e is ApiException ? e.message : ApiService.pesanRamah(e),
          ),
          backgroundColor: const Color(0xFFB34040),
        ),
      );
    } finally {
      if (mounted) setState(() => busyId = null);
    }
  }

  List<Skripsi> get riwayat => semua
      .where((item) => item.status == 'disetujui' || item.status == 'ditolak')
      .take(5)
      .toList();

  @override
  Widget build(BuildContext context) {
    final d = dashboard;
    final disetujui = d?.totalDisetujui ?? 0;

    return RefreshIndicator(
      onRefresh: muatSemua,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        children: [
          ProfilHeader(auth: widget.auth, onLogout: widget.onLogout),
          const SizedBox(height: 20),
          SectionTitle(
            title: 'Dashboard Kaprodi',
            subtitle:
                'Tinjau pengajuan, pantau pemetaan peminatan, dan lihat riwayat '
                'keputusan.',
          ),
          if (memuatDashboard)
            const LoadingState(label: 'Memuat statistik...')
          else if (errorDashboard != null)
            ErrorState(message: errorDashboard!, onRetry: muatDashboard)
          else
            StatGrid(
              children: [
                StatTile(
                  label: 'Menunggu tinjauan',
                  value: '${pending.length}',
                  icon: Icons.pending_actions_outlined,
                  accent: const Color(0xFFFBBF24),
                  onTap: () => bukaPersetujuan(),
                ),
                StatTile(
                  label: 'Disetujui',
                  value: formatAngka(disetujui),
                  icon: Icons.verified_outlined,
                  accent: const Color(0xFF4ADE80),
                  onTap: () => bukaDaftarSkripsi(status: 'disetujui'),
                ),
                StatTile(
                  label: 'Total skripsi',
                  value: formatAngka(d?.totalSkripsi ?? 0),
                  icon: Icons.menu_book_outlined,
                  accent: warnaAccent,
                  onTap: () => bukaDaftarSkripsi(),
                ),
                StatTile(
                  label: 'Total mahasiswa',
                  value: formatAngka(d?.totalMahasiswa ?? 0),
                  icon: Icons.groups_outlined,
                  accent: warnaSa,
                  onTap: bukaPemetaan,
                ),
              ],
            ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => bukaPersetujuan(),
                  style: FilledButton.styleFrom(
                    backgroundColor: warnaPrimary,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  icon: const Icon(Icons.fact_check_outlined),
                  label: const Text('Persetujuan'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: bukaPemetaan,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  icon: const Icon(Icons.insights_outlined),
                  label: const Text('Pemetaan'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          SectionTitle(
            title: 'Menunggu persetujuan',
            subtitle: 'Periksa berkas sebelum memberi keputusan.',
            actionLabel: pending.isEmpty ? null : 'Lihat semua',
            onAction: pending.isEmpty ? null : () => bukaPersetujuan(),
          ),
          _daftarPending(),
          const SizedBox(height: 24),
          SectionTitle(
            title: 'Pemetaan peminatan',
            subtitle: 'Sebaran mahasiswa per peminatan.',
            actionLabel: 'Detail',
            onAction: bukaPemetaan,
          ),
          _kartuPemetaan(),
          const SizedBox(height: 14),
          PemetaanAngkatanSection(
            data: pemetaan,
            isLoading: memuatPemetaan,
            errorMessage: errorPemetaan,
            onRetry: muatPemetaan,
          ),
          const SizedBox(height: 24),
          SectionTitle(
            title: 'Status repository',
            subtitle: 'Komposisi seluruh pengajuan. Ketuk status untuk detail.',
            actionLabel: 'Lihat semua',
            onAction: () => bukaDaftarSkripsi(),
          ),
          _statusRepository(),
          const SizedBox(height: 24),
          SectionTitle(
            title: 'Riwayat keputusan',
            subtitle: 'Keputusan terbaru yang sudah tercatat.',
            actionLabel: riwayat.isEmpty ? null : 'Lihat semua',
            onAction: riwayat.isEmpty ? null : () => bukaPersetujuan(tab: 1),
          ),
          _daftarRiwayat(),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _daftarPending() {
    if (memuatPengajuan) {
      return const AppCard(child: LoadingState(label: 'Memuat pengajuan...'));
    }
    if (errorPengajuan != null) {
      return ErrorState(message: errorPengajuan!, onRetry: muatPengajuan);
    }
    if (pending.isEmpty) {
      return const EmptyState(
        title: 'Tidak ada pengajuan menunggu',
        message: 'Semua pengajuan sudah ditinjau.',
        icon: Icons.task_alt_outlined,
      );
    }

    return Column(
      children: pending
          .take(3)
          .map(
            (item) => PengajuanCard(
              skripsi: item,
              showActions: true,
              busy: busyId == item.id,
              onSetujui: () => setujui(item),
              onTolak: () => tolak(item),
            ),
          )
          .toList(),
    );
  }

  Widget _kartuPemetaan() {
    if (memuatPemetaan) {
      return const AppCard(child: LoadingState(label: 'Memuat pemetaan...'));
    }
    if (errorPemetaan != null) {
      return ErrorState(message: errorPemetaan!, onRetry: muatPemetaan);
    }
    final p = pemetaan;
    if (p == null) {
      return const EmptyState(
        title: 'Pemetaan belum tersedia',
        message: 'Coba muat ulang beberapa saat lagi.',
        icon: Icons.insights_outlined,
      );
    }

    return AppCard(
      child: Column(
        children: [
          MiniProgress(
            label: 'Business Intelligence',
            value: p.totalBi,
            total: p.totalMahasiswa,
            color: warnaAccent,
          ),
          MiniProgress(
            label: 'Smart Agriculture',
            value: p.totalSa,
            total: p.totalMahasiswa,
            color: warnaSa,
          ),
          MiniProgress(
            label: 'Belum memilih',
            value: p.totalBelumMemilih,
            total: p.totalMahasiswa,
            color: const Color(0xFFFBBF24),
          ),
          if (p.totalLainnya > 0)
            MiniProgress(
              label: 'Data lama',
              value: p.totalLainnya,
              total: p.totalMahasiswa,
              color: warnaMuted,
            ),
          const SizedBox(height: 2),
          Row(
            children: [
              Text(
                '${formatAngka(p.totalMemilihValid)} dari '
                '${formatAngka(p.totalMahasiswa)} sudah memilih',
                style: const TextStyle(color: warnaMuted, fontSize: 11),
              ),
              const Spacer(),
              Text(
                formatPersen(p.totalMemilihValid, p.totalMahasiswa),
                style: const TextStyle(
                  color: warnaAccent,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          if (p.totalLainnya > 0) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Data lama berisi nilai peminatan lama di luar BI/SA dan '
                'tetap dihitung dalam total mahasiswa.',
                style: const TextStyle(
                  color: warnaMuted,
                  fontSize: 10,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _statusRepository() {
    if (memuatDashboard) {
      return const AppCard(child: LoadingState(label: 'Memuat status...'));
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

    return AppCard(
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
    );
  }

  Widget _daftarRiwayat() {
    if (memuatPengajuan) {
      return const AppCard(child: LoadingState(label: 'Memuat riwayat...'));
    }
    if (errorPengajuan != null) {
      return ErrorState(message: errorPengajuan!, onRetry: muatPengajuan);
    }
    if (riwayat.isEmpty) {
      return const EmptyState(
        title: 'Belum ada riwayat keputusan',
        message: 'Keputusan persetujuan akan tampil di sini.',
        icon: Icons.history_outlined,
      );
    }
    return Column(
      children: riwayat
          .map((item) => RiwayatPengajuanCard(skripsi: item))
          .toList(),
    );
  }
}

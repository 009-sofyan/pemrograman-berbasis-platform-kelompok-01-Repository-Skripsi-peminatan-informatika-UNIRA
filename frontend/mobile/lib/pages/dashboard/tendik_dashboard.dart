import 'package:flutter/material.dart';

import '../../models/dashboard.dart';
import '../../models/mahasiswa.dart';
import '../../models/registration.dart';
import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import '../../utils/dialog_keputusan.dart';
import '../../utils/format.dart';
import '../../widgets/dashboard_ui.dart';
import '../daftar_skripsi_page.dart';
import '../mahasiswa_list_page.dart';
import '../registrasi_page.dart';

class TendikDashboard extends StatefulWidget {
  const TendikDashboard({
    super.key,
    required this.auth,
    required this.onLogout,
  });

  final AuthService auth;
  final Future<void> Function() onLogout;

  @override
  State<TendikDashboard> createState() => _TendikDashboardState();
}

class _TendikDashboardState extends State<TendikDashboard> {
  DashboardData? dashboard;
  RegistrationPage? registrasi;
  List<MahasiswaData> mahasiswa = [];

  bool memuatDashboard = true;
  bool memuatRegistrasi = true;
  bool memuatMahasiswa = true;
  String? errorDashboard;
  String? errorRegistrasi;
  String? errorMahasiswa;
  int? busyId;

  @override
  void initState() {
    super.initState();
    muatSemua();
  }

  Future<void> muatSemua() async {
    await Future.wait([
      muatDashboard(),
      muatRegistrasi(),
      muatMahasiswa(),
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

  Future<void> muatRegistrasi() async {
    final token = widget.auth.token;
    if (token == null) return;
    setState(() {
      memuatRegistrasi = true;
      errorRegistrasi = null;
    });
    try {
      final hasil = await ApiService.getRegistrations(
        token: token,
        status: 'PENDING_VERIFICATION',
        page: 1,
        limit: 3,
      );
      if (!mounted) return;
      setState(() {
        registrasi = hasil;
        memuatRegistrasi = false;
      });
    } on UnauthorizedException {
      await widget.auth.logout();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        errorRegistrasi =
            e is ApiException ? e.message : ApiService.pesanRamah(e);
        memuatRegistrasi = false;
      });
    }
  }

  Future<void> muatMahasiswa() async {
    final token = widget.auth.token;
    if (token == null) return;
    setState(() {
      memuatMahasiswa = true;
      errorMahasiswa = null;
    });
    try {
      final hasil = await ApiService.getMahasiswaList(token: token);
      if (!mounted) return;
      setState(() {
        mahasiswa = hasil;
        memuatMahasiswa = false;
      });
    } on UnauthorizedException {
      await widget.auth.logout();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        errorMahasiswa =
            e is ApiException ? e.message : ApiService.pesanRamah(e);
        memuatMahasiswa = false;
      });
    }
  }

  Future<void> bukaRegistrasi() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const RegistrasiPage()),
    );
    if (mounted) await muatSemua();
  }

  Future<void> bukaMahasiswa() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const MahasiswaListPage()),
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
    if (mounted) await muatSemua();
  }

  Future<void> setujui(RegistrationItem item) async {
    if (busyId != null) return;
    final hasil = await dialogSetujuiRegistrasi(context, item: item);
    if (!hasil.confirmed || !mounted) return;

    await _jalankan(
      item.id,
      () => ApiService.approveRegistration(
        id: item.id,
        token: widget.auth.token!,
        nim: hasil.nim,
        programStudi: hasil.programStudi,
      ),
      'Pendaftaran ${item.nama} disetujui.',
    );
  }

  Future<void> tolak(RegistrationItem item) async {
    if (busyId != null) return;
    final hasil = await dialogTolakRegistrasi(context, item: item);
    if (!hasil.confirmed || !mounted) return;

    await _jalankan(
      item.id,
      () => ApiService.rejectRegistration(
        id: item.id,
        token: widget.auth.token!,
        alasan: hasil.alasan,
      ),
      'Pendaftaran ${item.nama} ditolak.',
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
          content: Text(e is ApiException ? e.message : ApiService.pesanRamah(e)),
          backgroundColor: const Color(0xFFB34040),
        ),
      );
    } finally {
      if (mounted) setState(() => busyId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pending = registrasi?.items ?? const <RegistrationItem>[];
    final belumMemilih =
        mahasiswa.where((item) => item.peminatan == null).length;

    return RefreshIndicator(
      onRefresh: muatSemua,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        children: [
          ProfilHeader(auth: widget.auth, onLogout: widget.onLogout),
          const SizedBox(height: 20),
          SectionTitle(
            title: 'Dashboard Tendik',
            subtitle:
                'Verifikasi pendaftaran dan kelola data akademik mahasiswa.',
          ),
          if (memuatDashboard)
            const LoadingState(label: 'Memuat statistik...')
          else if (errorDashboard != null)
            ErrorState(message: errorDashboard!, onRetry: muatDashboard)
          else
            StatGrid(
              children: [
                StatTile(
                  label: 'Menunggu verifikasi',
                  value: '${registrasi?.countOf('PENDING_VERIFICATION') ?? 0}',
                  icon: Icons.pending_actions_outlined,
                  accent: const Color(0xFFFBBF24),
                  onTap: bukaRegistrasi,
                ),
                StatTile(
                  label: 'Mahasiswa aktif',
                  value: '${registrasi?.countOf('ACTIVE') ?? 0}',
                  icon: Icons.verified_user_outlined,
                  accent: const Color(0xFF4ADE80),
                  onTap: bukaMahasiswa,
                ),
                StatTile(
                  label: 'Total mahasiswa',
                  value: formatAngka(dashboard?.totalMahasiswa ?? 0),
                  icon: Icons.groups_outlined,
                  accent: warnaAccent,
                  onTap: bukaMahasiswa,
                ),
                StatTile(
                  label: 'Total skripsi',
                  value: formatAngka(dashboard?.totalSkripsi ?? 0),
                  icon: Icons.menu_book_outlined,
                  accent: warnaSa,
                  onTap: () => bukaDaftarSkripsi(),
                ),
              ],
            ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: bukaRegistrasi,
                  style: FilledButton.styleFrom(
                    backgroundColor: warnaPrimary,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  icon: const Icon(Icons.how_to_reg_outlined),
                  label: const Text('Verifikasi'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: bukaMahasiswa,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  icon: const Icon(Icons.people_outline),
                  label: const Text('Data Mahasiswa'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          SectionTitle(
            title: 'Pendaftaran menunggu',
            subtitle: 'Lengkapi NIM dan prodi sebelum akun diaktifkan.',
            actionLabel: pending.isEmpty ? null : 'Lihat semua',
            onAction: pending.isEmpty ? null : bukaRegistrasi,
          ),
          _daftarRegistrasi(pending),
          const SizedBox(height: 24),
          SectionTitle(
            title: 'Data mahasiswa terbaru',
            subtitle: 'Total ${mahasiswa.length} mahasiswa, '
                '$belumMemilih belum memilih peminatan.',
            actionLabel: mahasiswa.isEmpty ? null : 'Lihat semua',
            onAction: mahasiswa.isEmpty ? null : bukaMahasiswa,
          ),
          _daftarMahasiswa(),
          const SizedBox(height: 24),
          SectionTitle(
            title: 'Status skripsi',
            subtitle: 'Distribusi status seluruh pengajuan.',
            actionLabel: 'Lihat semua',
            onAction: () => bukaDaftarSkripsi(),
          ),
          _statusSkripsi(),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _daftarRegistrasi(List<RegistrationItem> pending) {
    if (memuatRegistrasi) {
      return const AppCard(child: LoadingState(label: 'Memuat pendaftaran...'));
    }
    if (errorRegistrasi != null) {
      return ErrorState(message: errorRegistrasi!, onRetry: muatRegistrasi);
    }
    if (pending.isEmpty) {
      return const EmptyState(
        title: 'Tidak ada pendaftar menunggu',
        message: 'Semua pendaftaran sudah diverifikasi.',
        icon: Icons.verified_user_outlined,
      );
    }

    return Column(
      children: pending.map((item) => _kartuRegistrasi(item)).toList(),
    );
  }

  Widget _kartuRegistrasi(RegistrationItem item) {
    final busy = busyId == item.id;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.nama,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                ),
                StatusBadge(
                  label: item.statusLabel,
                  color: warnaStatusAkun(item.status),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              item.email,
              style: const TextStyle(color: warnaMuted, fontSize: 12),
            ),
            const SizedBox(height: 8),
            Text(
              'NIM klaim: ${item.nimClaim ?? '-'} • '
              '${item.programStudiClaim ?? 'Prodi belum diisi'}',
              style: const TextStyle(color: warnaMuted, fontSize: 11),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: busy ? null : () => setujui(item),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF2E9E6B),
                    ),
                    icon: busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.check_circle_outline, size: 18),
                    label: const Text('Setujui'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: busy ? null : () => tolak(item),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFF87171),
                      side: const BorderSide(color: Color(0xFF6B3340)),
                    ),
                    icon: const Icon(Icons.cancel_outlined, size: 18),
                    label: const Text('Tolak'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _daftarMahasiswa() {
    if (memuatMahasiswa) {
      return const AppCard(child: LoadingState(label: 'Memuat mahasiswa...'));
    }
    if (errorMahasiswa != null) {
      return ErrorState(message: errorMahasiswa!, onRetry: muatMahasiswa);
    }
    if (mahasiswa.isEmpty) {
      return const EmptyState(
        title: 'Belum ada data mahasiswa',
        message: 'Data akan tampil setelah pendaftaran diverifikasi.',
        icon: Icons.groups_outlined,
      );
    }

    return Column(
      children: mahasiswa.take(5).map((item) {
        final warna = item.peminatan == 'Smart Agriculture'
            ? warnaSa
            : item.peminatan == 'Business Intelligence'
                ? warnaAccent
                : const Color(0xFFFBBF24);

        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: AppCard(
            onTap: bukaMahasiswa,
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 19,
                  backgroundColor: warna.withValues(alpha: 0.18),
                  child: Text(
                    item.nama.isEmpty ? '?' : item.nama[0].toUpperCase(),
                    style: TextStyle(color: warna, fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.nama,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${item.nim} • ${item.programStudi}',
                        style: const TextStyle(
                          color: warnaMuted,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                StatusBadge(
                  label: item.peminatan == null ? 'Belum' : item.peminatanLabel,
                  color: warna,
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _statusSkripsi() {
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
}

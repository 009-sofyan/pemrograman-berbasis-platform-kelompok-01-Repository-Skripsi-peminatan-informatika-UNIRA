import 'package:flutter/material.dart';

import '../../models/dashboard.dart';
import '../../models/mahasiswa.dart';
import '../../models/verification_queue.dart';
import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import '../../utils/dialog_keputusan.dart';
import '../../utils/format.dart';
import '../../widgets/dashboard_ui.dart';
import '../antrean_verifikasi_page.dart';
import '../daftar_skripsi_page.dart';
import '../mahasiswa_list_page.dart';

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
  VerificationQueuePage? antrean;
  List<MahasiswaData> mahasiswa = [];

  bool memuatDashboard = true;
  bool memuatAntrean = true;
  bool memuatMahasiswa = true;
  String? errorDashboard;
  String? errorAntrean;
  String? errorMahasiswa;
  String? busyUid;
  String? simatMode;

  @override
  void initState() {
    super.initState();
    muatSemua();
  }

  Future<void> muatSemua() async {
    await Future.wait([
      muatDashboard(),
      muatAntrean(),
      muatMahasiswa(),
      muatSimatMode(),
    ]);
  }

  Future<void> muatSimatMode() async {
    try {
      final config = await ApiService.getSimatConfig();
      if (!mounted) return;
      final mode = config['mode']?.toString();
      if (mode != null && mode.isNotEmpty) {
        setState(() {
          simatMode = mode;
        });
      }
    } catch (_) {
      // Mode SIMAT hanya petunjuk label; kegagalan konfigurasi tidak boleh
      // menggagalkan pemuatan dashboard.
    }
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

  Future<void> muatAntrean() async {
    final token = widget.auth.token;
    if (token == null) return;
    setState(() {
      memuatAntrean = true;
      errorAntrean = null;
    });
    try {
      final hasil = await ApiService.getVerificationQueue(
        token: token,
        kategori: 'SEMUA',
        status: 'PENDING_VERIFICATION',
        page: 1,
        limit: 3,
      );
      if (!mounted) return;
      setState(() {
        antrean = hasil;
        memuatAntrean = false;
      });
    } on UnauthorizedException {
      await widget.auth.logout();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        errorAntrean = e is ApiException ? e.message : ApiService.pesanRamah(e);
        memuatAntrean = false;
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
        errorMahasiswa = e is ApiException
            ? e.message
            : ApiService.pesanRamah(e);
        memuatMahasiswa = false;
      });
    }
  }

  Future<void> bukaAntrean({String kategori = 'SEMUA'}) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AntreanVerifikasiPage(initialKategori: kategori),
      ),
    );
    if (mounted) await muatSemua();
  }

  Future<void> setujuiAntrean(VerificationQueueItem item) async {
    if (busyUid != null) return;
    if (item.isLocal) {
      final reg = item.registration;
      if (reg == null) return;
      final hasil = await dialogSetujuiRegistrasi(context, item: reg);
      if (!hasil.confirmed || !mounted) return;
      await _jalankanAntrean(
        item,
        () => ApiService.approveRegistration(
          id: reg.id,
          token: widget.auth.token!,
          nim: hasil.nim,
          programStudi: hasil.programStudi,
        ),
        'Pendaftaran ${reg.nama} disetujui.',
      );
      return;
    }

    final link = item.link;
    if (link == null || link.target == null) return;
    final yakin = await dialogSetujuiTautanSimat(context, item: link);
    if (!yakin || !mounted) return;
    await _jalankanAntrean(
      item,
      () => ApiService.approveSimatLinkRequest(
        id: link.id,
        token: widget.auth.token!,
      ),
      link.isNewAccount
          ? 'Akun ${link.simatNama} diaktifkan dan ditautkan ke SIMAT.'
          : 'Identitas SIMAT ${link.simatNama} ditautkan.',
    );
  }

  Future<void> tolakAntrean(VerificationQueueItem item) async {
    if (busyUid != null) return;
    if (item.isLocal) {
      final reg = item.registration;
      if (reg == null) return;
      final hasil = await dialogTolakRegistrasi(context, item: reg);
      if (!hasil.confirmed || !mounted) return;
      await _jalankanAntrean(
        item,
        () => ApiService.rejectRegistration(
          id: reg.id,
          token: widget.auth.token!,
          alasan: hasil.alasan,
        ),
        'Pendaftaran ${reg.nama} ditolak.',
      );
      return;
    }

    final link = item.link;
    if (link == null) return;
    final hasil = await dialogTolakTautanSimat(context, item: link);
    if (!hasil.confirmed || !mounted) return;
    await _jalankanAntrean(
      item,
      () => ApiService.rejectSimatLinkRequest(
        id: link.id,
        token: widget.auth.token!,
        alasan: hasil.alasan,
      ),
      'Permintaan penautan ${link.simatNama} ditolak.',
    );
  }

  Future<void> _jalankanAntrean(
    VerificationQueueItem item,
    Future<void> Function() aksi,
    String sukses,
  ) async {
    setState(() => busyUid = item.uid);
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
      if (mounted) setState(() => busyUid = null);
    }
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

  @override
  Widget build(BuildContext context) {
    final pending = antrean?.items ?? const <VerificationQueueItem>[];
    final belumMemilih = mahasiswa
        .where((item) => item.peminatan == null)
        .length;
    final menungguSemua = antrean?.pendingOf('SEMUA') ?? 0;
    final menungguSimat = antrean?.pendingOf('SIMAT') ?? 0;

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
                  value: '$menungguSemua',
                  icon: Icons.pending_actions_outlined,
                  accent: const Color(0xFFFBBF24),
                  onTap: bukaAntrean,
                ),
                StatTile(
                  label: 'Mahasiswa aktif',
                  value: '${antrean?.countOf('ACTIVE') ?? 0}',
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
                  label: 'SIMAT menunggu',
                  value: '$menungguSimat',
                  icon: Icons.link_outlined,
                  accent: const Color(0xFF60A5FA),
                  onTap: () => bukaAntrean(kategori: 'SIMAT'),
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
                  onPressed: bukaAntrean,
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
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => bukaAntrean(kategori: 'SIMAT'),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              icon: const Icon(Icons.link_outlined),
              label: Text(
                'Antrean SIMAT UNIRA'
                '${menungguSimat > 0 ? ' ($menungguSimat menunggu)' : ''}',
              ),
            ),
          ),
          const SizedBox(height: 24),
          SectionTitle(
            title: 'Antrean Verifikasi Mahasiswa',
            subtitle:
                'Registrasi lokal dan pengajuan penautan SIMAT UNIRA dalam '
                'satu antrean tanpa duplikasi.',
            actionLabel: pending.isEmpty ? null : 'Lihat semua',
            onAction: pending.isEmpty ? null : bukaAntrean,
          ),
          _daftarAntrean(pending),
          const SizedBox(height: 24),
          SectionTitle(
            title: 'Data mahasiswa terbaru',
            subtitle:
                'Total ${mahasiswa.length} mahasiswa, '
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

  Widget _daftarAntrean(List<VerificationQueueItem> pending) {
    if (memuatAntrean) {
      return const AppCard(child: LoadingState(label: 'Memuat antrean...'));
    }
    if (errorAntrean != null) {
      return ErrorState(message: errorAntrean!, onRetry: muatAntrean);
    }
    if (pending.isEmpty) {
      return const EmptyState(
        title: 'Antrean verifikasi kosong',
        message: 'Registrasi lokal dan pengajuan penautan SIMAT akan muncul di sini.',
        icon: Icons.verified_user_outlined,
      );
    }

    return Column(children: pending.map(_kartuAntrean).toList());
  }

  Widget _kartuAntrean(VerificationQueueItem item) {
    final busy = busyUid == item.uid;
    final link = item.link;
    final target = link?.target;
    final warnaKategori = item.isSimat
        ? const Color(0xFFC4B5FD)
        : const Color(0xFF7DD3FC);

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
                  color: warnaStatusAkun(
                    item.isSimat && item.status == 'ACTIVE'
                        ? 'ACTIVE'
                        : item.status,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              item.email,
              style: const TextStyle(color: warnaMuted, fontSize: 12),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                StatusBadge(label: item.kategoriLabel, color: warnaKategori),
                if (item.isLocal) ...[
                  StatusBadge(
                    label: 'NIM: ${item.registration?.nimClaim ?? '-'}',
                    color: warnaMuted,
                  ),
                  StatusBadge(
                    label:
                        item.registration?.programStudiClaim ??
                        'Prodi belum diisi',
                    color: warnaMuted,
                  ),
                ] else if (link != null) ...[
                  StatusBadge(
                    label: link.isNewAccount ? 'Akun baru' : 'Akun lama',
                    color: link.isNewAccount
                        ? const Color(0xFF60A5FA)
                        : warnaAccent,
                  ),
                  StatusBadge(
                    label: 'SIMAT: ${link.providerUserId}',
                    color: warnaMuted,
                  ),
                ],
              ],
            ),
            if (item.isSimat && link != null) ...[
              const SizedBox(height: 8),
              Text(
                target == null
                    ? 'Belum ada akun Repository tujuan'
                    : 'Tujuan: ${target.nama} (${target.email}) · '
                          '${target.roleLabel} · '
                          '${target.nim ?? target.claimNim ?? "Tanpa NIM"}',
                style: const TextStyle(color: warnaMuted, fontSize: 11),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: busy || (item.isSimat && target == null)
                        ? null
                        : () => setujuiAntrean(item),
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
                    label: Text(
                      item.isSimat && (link?.isNewAccount ?? false)
                          ? 'Aktifkan & tautkan'
                          : 'Setujui',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: busy ? null : () => tolakAntrean(item),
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
                ProfilAvatar(
                  nama: item.nama,
                  fotoUrl: item.fotoUrl,
                  radius: 19,
                  accent: warna,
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
                        item.email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: warnaMuted, fontSize: 11),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${item.nim} • ${item.programStudi}',
                        style: const TextStyle(color: warnaMuted, fontSize: 11),
                      ),
                      const SizedBox(height: 6),
                      SimatLinkBadge(
                        linked: item.simatLinked,
                        identitySource: item.identitySource,
                        mode: simatMode,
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

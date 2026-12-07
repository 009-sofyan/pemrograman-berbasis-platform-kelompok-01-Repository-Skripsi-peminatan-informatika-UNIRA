import 'package:flutter/material.dart';

import '../models/skripsi.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../utils/dialog_keputusan.dart';
import '../widgets/dashboard_ui.dart';
import '../widgets/pengajuan_card.dart';

class PersetujuanPage extends StatefulWidget {
  const PersetujuanPage({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  State<PersetujuanPage> createState() => _PersetujuanPageState();
}

class _PersetujuanPageState extends State<PersetujuanPage> {
  static const pageSize = 8;

  List<Skripsi> pending = [];
  List<Skripsi> semua = [];
  bool isLoading = true;
  String? errorMessage;
  int? busyId;
  String riwayatFilter = '';
  String riwayatCari = '';
  String pendingCari = '';
  int halamanPending = 1;
  int halamanRiwayat = 1;
  final cariController = TextEditingController();
  final cariPendingController = TextEditingController();

  @override
  void initState() {
    super.initState();
    muat();
  }

  @override
  void dispose() {
    cariController.dispose();
    cariPendingController.dispose();
    super.dispose();
  }

  List<Skripsi> get pendingTampil {
    final kata = pendingCari.trim().toLowerCase();
    if (kata.isEmpty) return pending;
    return pending
        .where(
          (item) =>
              item.judul.toLowerCase().contains(kata) ||
              item.namaMahasiswa.toLowerCase().contains(kata) ||
              (item.nim ?? '').toLowerCase().contains(kata),
        )
        .toList();
  }

  int _halamanAktif(int halaman, int total) {
    final jumlah = (total / pageSize).ceil();
    if (jumlah < 1) return 1;
    return halaman.clamp(1, jumlah);
  }

  List<Skripsi> _potongHalaman(List<Skripsi> items, int halaman) {
    final mulai = (halaman - 1) * pageSize;
    if (mulai >= items.length) return const [];
    final akhir = mulai + pageSize < items.length
        ? mulai + pageSize
        : items.length;
    return items.sublist(mulai, akhir);
  }

  String _persen(int nilai, int total) => total <= 0
      ? '0% dari skripsi'
      : '${((nilai / total) * 100).round()}% dari skripsi';

  Future<void> muat() async {
    final token = AuthService.instance.token;
    if (token == null) {
      setState(() {
        isLoading = false;
        errorMessage = 'Sesi kamu sudah berakhir. Silakan masuk kembali.';
      });
      return;
    }

    setState(() {
      isLoading = true;
      errorMessage = null;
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
        isLoading = false;
      });
    } on UnauthorizedException catch (e) {
      await AuthService.instance.logout();
      if (!mounted) return;
      setState(() {
        errorMessage = e.message;
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        errorMessage = e is ApiException ? e.message : ApiService.pesanRamah(e);
        isLoading = false;
      });
    }
  }

  List<Skripsi> get riwayat {
    final kata = riwayatCari.trim().toLowerCase();
    return semua.where((item) {
      if (item.status != 'disetujui' && item.status != 'ditolak') return false;
      if (riwayatFilter.isNotEmpty && item.status != riwayatFilter) return false;
      if (kata.isEmpty) return true;
      return item.judul.toLowerCase().contains(kata) ||
          item.namaMahasiswa.toLowerCase().contains(kata) ||
          (item.nim ?? '').toLowerCase().contains(kata);
    }).toList();
  }

  Future<void> setujui(Skripsi item) async {
    if (busyId != null) return;
    final yakin = await konfirmasiAksi(
      context,
      title: 'Setujui pengajuan?',
      message: 'Pengajuan "${item.judul}" akan berstatus disetujui dan tampil '
          'di katalog publik.',
      confirmLabel: 'Ya, setujui',
    );
    if (!yakin || !mounted) return;

    await _jalankan(
      item.id,
      () => ApiService.approveSkripsi(
        id: item.id,
        token: AuthService.instance.token!,
      ),
      sukses: 'Pengajuan berhasil disetujui.',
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
        token: AuthService.instance.token!,
        alasan: hasil.alasan,
      ),
      sukses: 'Pengajuan berhasil ditolak.',
    );
  }

  Future<void> _jalankan(
    int id,
    Future<void> Function() aksi, {
    required String sukses,
  }) async {
    setState(() => busyId = id);
    try {
      await aksi();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(sukses), backgroundColor: Colors.green),
      );
      await muat();
    } on UnauthorizedException catch (e) {
      await AuthService.instance.logout();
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
    return DefaultTabController(
      length: 2,
      initialIndex: widget.initialTab,
      child: Scaffold(
        backgroundColor: warnaBg,
        appBar: AppBar(
          backgroundColor: warnaCard,
          foregroundColor: Colors.white,
          title: const Text('Persetujuan Skripsi'),
          actions: [
            IconButton(
              tooltip: 'Muat ulang',
              onPressed: isLoading ? null : muat,
              icon: const Icon(Icons.refresh),
            ),
          ],
          bottom: TabBar(
            indicatorColor: warnaAccent,
            labelColor: Colors.white,
            unselectedLabelColor: warnaMuted,
            tabs: [
              Tab(text: 'Menunggu (${pending.length})'),
              Tab(text: 'Riwayat (${riwayat.length})'),
            ],
          ),
        ),
        body: isLoading && pending.isEmpty && semua.isEmpty
            ? const LoadingState(label: 'Memuat pengajuan...')
            : errorMessage != null
                ? ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      ErrorState(message: errorMessage!, onRetry: muat),
                    ],
                  )
                : TabBarView(
                    children: [
                      _daftarPending(),
                      _daftarRiwayat(),
                    ],
                  ),
      ),
    );
  }

  Widget _ringkasan() {
    final disetujui = semua.where((item) => item.status == 'disetujui').length;
    final ditolak = semua.where((item) => item.status == 'ditolak').length;

    return StatGrid(
      children: [
        StatTile(
          label: 'Menunggu',
          value: '${pending.length}',
          icon: Icons.pending_actions_outlined,
          accent: const Color(0xFFFBBF24),
          caption: 'Pengajuan baru masuk',
        ),
        StatTile(
          label: 'Disetujui',
          value: '$disetujui',
          icon: Icons.check_circle_outline,
          accent: const Color(0xFF4ADE80),
          caption: _persen(disetujui, semua.length),
        ),
        StatTile(
          label: 'Ditolak',
          value: '$ditolak',
          icon: Icons.cancel_outlined,
          accent: const Color(0xFFF87171),
          caption: _persen(ditolak, semua.length),
        ),
        StatTile(
          label: 'Total skripsi',
          value: '${semua.length}',
          icon: Icons.menu_book_outlined,
          accent: warnaAccent,
          caption: 'Seluruh repository',
        ),
      ],
    );
  }

  Widget _kotakCari({
    required TextEditingController controller,
    required String hint,
    required ValueChanged<String> onChanged,
  }) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: const Icon(Icons.search),
        filled: true,
        fillColor: const Color(0xFF171A30),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  Widget _pager({
    required int total,
    required int halaman,
    required String label,
    required ValueChanged<int> onChanged,
  }) {
    final jumlahHalaman = (total / pageSize).ceil();
    if (jumlahHalaman <= 1) return const SizedBox.shrink();
    final aktif = halaman.clamp(1, jumlahHalaman);
    final akhir = aktif * pageSize < total ? aktif * pageSize : total;

    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${(aktif - 1) * pageSize + 1}-$akhir dari $total $label',
              style: const TextStyle(color: warnaMuted, fontSize: 11),
            ),
          ),
          IconButton(
            tooltip: 'Halaman sebelumnya',
            onPressed: aktif > 1 ? () => onChanged(aktif - 1) : null,
            icon: const Icon(Icons.chevron_left),
          ),
          Text(
            '$aktif / $jumlahHalaman',
            style: const TextStyle(color: Colors.white, fontSize: 12),
          ),
          IconButton(
            tooltip: 'Halaman berikutnya',
            onPressed:
                aktif < jumlahHalaman ? () => onChanged(aktif + 1) : null,
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
    );
  }

  Widget _daftarPending() {
    final hasil = pendingTampil;
    final aktif = _halamanAktif(halamanPending, hasil.length);
    final daftar = _potongHalaman(hasil, aktif);

    return RefreshIndicator(
      onRefresh: muat,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        children: [
          _ringkasan(),
          const SizedBox(height: 16),
          const InfoBanner(
            text: 'Periksa judul, data mahasiswa, dan PDF sebelum memberi '
                'keputusan. Setiap keputusan langsung tercatat.',
            icon: Icons.fact_check_outlined,
          ),
          const SizedBox(height: 12),
          _kotakCari(
            controller: cariPendingController,
            hint: 'Cari judul, nama, atau NIM...',
            onChanged: (value) => setState(() {
              pendingCari = value;
              halamanPending = 1;
            }),
          ),
          const SizedBox(height: 10),
          Text(
            '${hasil.length} pengajuan menunggu',
            style: const TextStyle(color: warnaMuted, fontSize: 12),
          ),
          const SizedBox(height: 10),
          if (pending.isEmpty)
            const EmptyState(
              title: 'Tidak ada pengajuan menunggu',
              message: 'Semua pengajuan sudah ditinjau.',
              icon: Icons.task_alt_outlined,
            )
          else if (hasil.isEmpty)
            const EmptyState(
              title: 'Tidak ada pengajuan yang cocok',
              message: 'Coba ubah kata kunci pencarian.',
              icon: Icons.search_off_outlined,
            )
          else
            ...daftar.map(
              (item) => PengajuanCard(
                skripsi: item,
                showActions: true,
                busy: busyId == item.id,
                onSetujui: () => setujui(item),
                onTolak: () => tolak(item),
              ),
            ),
          _pager(
            total: hasil.length,
            halaman: aktif,
            label: 'pengajuan',
            onChanged: (nilai) => setState(() => halamanPending = nilai),
          ),
        ],
      ),
    );
  }

  Widget _daftarRiwayat() {
    final hasil = riwayat;
    final aktif = _halamanAktif(halamanRiwayat, hasil.length);
    final daftar = _potongHalaman(hasil, aktif);

    return RefreshIndicator(
      onRefresh: muat,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        children: [
          _ringkasan(),
          const SizedBox(height: 16),
          _kotakCari(
            controller: cariController,
            hint: 'Cari judul, nama, atau NIM...',
            onChanged: (value) => setState(() {
              riwayatCari = value;
              halamanRiwayat = 1;
            }),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _chipRiwayat('Semua', ''),
              _chipRiwayat('Disetujui', 'disetujui'),
              _chipRiwayat('Ditolak', 'ditolak'),
            ],
          ),
          const SizedBox(height: 16),
          if (daftar.isEmpty)
            const EmptyState(
              title: 'Riwayat tidak ditemukan',
              message: 'Belum ada keputusan yang sesuai filter ini.',
              icon: Icons.history_outlined,
            )
          else
            ...daftar.map((item) => RiwayatPengajuanCard(skripsi: item)),
          _pager(
            total: hasil.length,
            halaman: aktif,
            label: 'keputusan',
            onChanged: (nilai) => setState(() => halamanRiwayat = nilai),
          ),
        ],
      ),
    );
  }

  Widget _chipRiwayat(String label, String value) {
    return ChoiceChip(
      label: Text(label),
      selected: riwayatFilter == value,
      selectedColor: const Color(0xFF49358A),
      backgroundColor: const Color(0xFF171A30),
      onSelected: (_) => setState(() {
        riwayatFilter = value;
        halamanRiwayat = 1;
      }),
    );
  }
}

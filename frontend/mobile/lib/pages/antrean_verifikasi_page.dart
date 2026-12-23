import 'package:flutter/material.dart';

import '../models/verification_queue.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../utils/dialog_keputusan.dart';
import '../utils/format.dart';
import '../widgets/dashboard_ui.dart';

class AntreanVerifikasiPage extends StatefulWidget {
  const AntreanVerifikasiPage({super.key, this.initialKategori = 'SEMUA'});

  final String initialKategori;

  @override
  State<AntreanVerifikasiPage> createState() => _AntreanVerifikasiPageState();
}

class _AntreanVerifikasiPageState extends State<AntreanVerifikasiPage> {
  final cariController = TextEditingController();
  List<VerificationQueueItem> items = [];
  Map<String, int> counts = {};
  Map<String, int> pendingByCategory = {};
  int total = 0;
  int page = 1;
  bool isLoading = true;
  bool memuatLagi = false;
  String? errorMessage;
  String kategori = 'SEMUA';
  String status = 'PENDING_VERIFICATION';
  String query = '';
  String? busyUid;

  static const limit = 20;

  @override
  void initState() {
    super.initState();
    kategori = widget.initialKategori;
    muat();
  }

  @override
  void dispose() {
    cariController.dispose();
    super.dispose();
  }

  Future<void> muat({bool tambah = false}) async {
    final token = AuthService.instance.token;
    if (token == null) {
      setState(() {
        isLoading = false;
        errorMessage = 'Sesi kamu sudah berakhir. Silakan masuk kembali.';
      });
      return;
    }

    if (tambah) {
      setState(() => memuatLagi = true);
    } else {
      setState(() {
        isLoading = true;
        errorMessage = null;
        page = 1;
      });
    }

    try {
      final hasil = await ApiService.getVerificationQueue(
        token: token,
        kategori: kategori,
        status: status.isEmpty ? null : status,
        q: query,
        page: tambah ? page + 1 : 1,
        limit: limit,
      );
      if (!mounted) return;
      setState(() {
        items = tambah ? [...items, ...hasil.items] : hasil.items;
        counts = hasil.counts;
        pendingByCategory = hasil.pendingByCategory;
        total = hasil.total;
        page = tambah ? page + 1 : 1;
        isLoading = false;
        memuatLagi = false;
      });
    } on UnauthorizedException catch (e) {
      await AuthService.instance.logout();
      if (!mounted) return;
      setState(() {
        errorMessage = e.message;
        isLoading = false;
        memuatLagi = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        errorMessage = e is ApiException ? e.message : ApiService.pesanRamah(e);
        isLoading = false;
        memuatLagi = false;
      });
    }
  }

  void ubahKategori(String value) {
    if (kategori == value) return;
    setState(() {
      kategori = value;
      items = [];
      page = 1;
    });
    muat();
  }

  void ubahStatus(String value) {
    if (status == value) return;
    setState(() {
      status = value;
      items = [];
      page = 1;
    });
    muat();
  }

  void cari() {
    final kata = cariController.text.trim();
    if (kata == query) return;
    setState(() {
      query = kata;
      items = [];
      page = 1;
    });
    muat();
  }

  Future<void> setujui(VerificationQueueItem item) async {
    if (busyUid != null) return;
    if (item.isLocal) {
      final reg = item.registration;
      if (reg == null) return;
      final hasil = await dialogSetujuiRegistrasi(context, item: reg);
      if (!hasil.confirmed || !mounted) return;
      await _jalankan(
        item,
        () => ApiService.approveRegistration(
          id: reg.id,
          token: AuthService.instance.token!,
          nim: hasil.nim,
          programStudi: hasil.programStudi,
        ),
        sukses: 'Pendaftaran ${reg.nama} disetujui.',
      );
      return;
    }

    final link = item.link;
    if (link == null || link.target == null) return;
    final yakin = await dialogSetujuiTautanSimat(context, item: link);
    if (!yakin || !mounted) return;
    await _jalankan(
      item,
      () => ApiService.approveSimatLinkRequest(
        id: link.id,
        token: AuthService.instance.token!,
      ),
      sukses: link.isNewAccount
          ? 'Akun ${link.simatNama} diaktifkan dan ditautkan ke SIMAT.'
          : 'Identitas SIMAT ${link.simatNama} berhasil ditautkan.',
    );
  }

  Future<void> tolak(VerificationQueueItem item) async {
    if (busyUid != null) return;
    if (item.isLocal) {
      final reg = item.registration;
      if (reg == null) return;
      final hasil = await dialogTolakRegistrasi(context, item: reg);
      if (!hasil.confirmed || !mounted) return;
      await _jalankan(
        item,
        () => ApiService.rejectRegistration(
          id: reg.id,
          token: AuthService.instance.token!,
          alasan: hasil.alasan,
        ),
        sukses: 'Pendaftaran ${reg.nama} ditolak.',
      );
      return;
    }

    final link = item.link;
    if (link == null) return;
    final hasil = await dialogTolakTautanSimat(context, item: link);
    if (!hasil.confirmed || !mounted) return;
    await _jalankan(
      item,
      () => ApiService.rejectSimatLinkRequest(
        id: link.id,
        token: AuthService.instance.token!,
        alasan: hasil.alasan,
      ),
      sukses: 'Permintaan penautan ${link.simatNama} ditolak.',
    );
  }

  Future<void> _jalankan(
    VerificationQueueItem item,
    Future<void> Function() aksi, {
    required String sukses,
  }) async {
    setState(() => busyUid = item.uid);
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

  Color _warnaKategori(VerificationQueueItem item) {
    return item.isSimat ? const Color(0xFFC4B5FD) : const Color(0xFF7DD3FC);
  }

  @override
  Widget build(BuildContext context) {
    final adaLagi = items.length < total;

    return Scaffold(
      backgroundColor: warnaBg,
      appBar: AppBar(
        backgroundColor: warnaCard,
        foregroundColor: Colors.white,
        title: const Text('Antrean Verifikasi Mahasiswa'),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: isLoading ? null : () => muat(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => muat(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          children: [
            const InfoBanner(
              text:
                  'Satu antrean untuk registrasi lokal dan integrasi SIMAT '
                  'UNIRA. Identitas SIMAT yang terverifikasi diproses melalui '
                  'alur persetujuan SIMAT agar aktivasi akun, data mahasiswa, '
                  'dan penautan identitas berjalan transaksional.',
              icon: Icons.verified_user_outlined,
              color: Color(0xFF60A5FA),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _chipKategori(
                  'Semua',
                  'SEMUA',
                  pendingByCategory['SEMUA'] ?? 0,
                ),
                _chipKategori(
                  'Registrasi Lokal',
                  'LOKAL',
                  pendingByCategory['LOKAL'] ?? 0,
                ),
                _chipKategori(
                  'SIMAT UNIRA',
                  'SIMAT',
                  pendingByCategory['SIMAT'] ?? 0,
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: cariController,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => cari(),
              decoration: InputDecoration(
                hintText: 'Cari nama, email, atau NIM...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  onPressed: cari,
                  icon: const Icon(Icons.arrow_forward),
                ),
                filled: true,
                fillColor: const Color(0xFF171A30),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _chipStatus(
                  'Menunggu',
                  'PENDING_VERIFICATION',
                  counts['PENDING_VERIFICATION'],
                ),
                _chipStatus('Aktif / Disetujui', 'ACTIVE', counts['ACTIVE']),
                _chipStatus('Ditolak', 'REJECTED', counts['REJECTED']),
                _chipStatus('Semua', '', null),
              ],
            ),
            const SizedBox(height: 16),
            if (isLoading)
              const LoadingState(label: 'Memuat antrean verifikasi...')
            else if (errorMessage != null)
              ErrorState(message: errorMessage!, onRetry: () => muat())
            else ...[
              Text(
                '$total mahasiswa ditemukan',
                style: const TextStyle(color: warnaMuted, fontSize: 12),
              ),
              const SizedBox(height: 10),
              if (items.isEmpty)
                EmptyState(
                  title: status == 'PENDING_VERIFICATION' && query.isEmpty
                      ? 'Antrean verifikasi kosong'
                      : 'Tidak ada mahasiswa yang cocok',
                  message:
                      kategori == 'SIMAT' && status == 'PENDING_VERIFICATION'
                      ? 'Permintaan penautan dari login SIMAT akan muncul di sini.'
                      : 'Belum ada data yang sesuai filter ini.',
                  icon: Icons.verified_user_outlined,
                )
              else
                ...items.map(_kartuItem),
              if (adaLagi && !isLoading) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: memuatLagi ? null : () => muat(tambah: true),
                    child: Text(
                      memuatLagi
                          ? 'Memuat...'
                          : 'Muat ${(total - items.length).clamp(0, limit)} lagi',
                    ),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _chipKategori(String label, String value, int jumlah) {
    return ChoiceChip(
      label: Text(jumlah > 0 ? '$label ($jumlah)' : label),
      selected: kategori == value,
      selectedColor: const Color(0xFF49358A),
      backgroundColor: const Color(0xFF171A30),
      onSelected: (_) => ubahKategori(value),
    );
  }

  Widget _chipStatus(String label, String value, int? jumlah) {
    final teks = jumlah == null ? label : '$label ($jumlah)';
    return ChoiceChip(
      label: Text(teks),
      selected: status == value,
      selectedColor: const Color(0xFF49358A),
      backgroundColor: const Color(0xFF171A30),
      onSelected: (_) => ubahStatus(value),
    );
  }

  Widget _kartuItem(VerificationQueueItem item) {
    final busy = busyUid == item.uid;
    final link = item.link;
    final target = link?.target;
    final warnaStatus = warnaStatusAkun(
      item.isSimat && item.status == 'ACTIVE' ? 'ACTIVE' : item.status,
    );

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
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                StatusBadge(label: item.statusLabel, color: warnaStatus),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              item.email,
              style: const TextStyle(color: warnaMuted, fontSize: 12),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                StatusBadge(
                  label: item.kategoriLabel,
                  color: _warnaKategori(item),
                ),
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
                    label: link.isNewAccount ? 'Akun baru SIMAT' : 'Akun lama',
                    color: link.isNewAccount
                        ? const Color(0xFF60A5FA)
                        : warnaAccent,
                  ),
                  StatusBadge(
                    label:
                        'SIMAT: ${link.providerUserId} · ${link.simatProgramStudi}',
                    color: warnaMuted,
                  ),
                  StatusBadge(
                    label: 'Status akademik: ${link.simatStatusAkademik}',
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
                    : 'Akun tujuan: ${target.nama} (${target.email}) · '
                          '${target.roleLabel} · '
                          '${target.nim ?? target.claimNim ?? "Tanpa NIM"}',
                style: const TextStyle(color: warnaMuted, fontSize: 11),
              ),
            ],
            const SizedBox(height: 8),
            Text(
              'Diajukan ${formatTanggalWaktu(item.createdAt)} · '
              '${item.accountId == null ? "Belum terpetakan" : "Akun #${item.accountId}"}',
              style: const TextStyle(color: warnaMuted, fontSize: 11),
            ),
            if ((item.rejectReason ?? '').isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF48252F),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Alasan: ${item.rejectReason}',
                  style: const TextStyle(
                    color: Color(0xFFFFC9C9),
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),
              ),
            ],
            if (item.isPending) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: busy || (item.isSimat && target == null)
                          ? null
                          : () => setujui(item),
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
            ] else ...[
              const SizedBox(height: 10),
              const Text(
                'Sudah diproses',
                style: TextStyle(
                  color: warnaMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

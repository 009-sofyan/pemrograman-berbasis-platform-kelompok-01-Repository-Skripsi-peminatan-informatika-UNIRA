import 'package:flutter/material.dart';

import '../models/registration.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../utils/dialog_keputusan.dart';
import '../utils/format.dart';
import '../widgets/dashboard_ui.dart';

class RegistrasiPage extends StatefulWidget {
  const RegistrasiPage({super.key});

  @override
  State<RegistrasiPage> createState() => _RegistrasiPageState();
}

class _RegistrasiPageState extends State<RegistrasiPage> {
  final cariController = TextEditingController();
  List<RegistrationItem> items = [];
  Map<String, int> counts = {};
  int total = 0;
  int page = 1;
  bool isLoading = true;
  bool memuatLagi = false;
  String? errorMessage;
  String status = 'PENDING_VERIFICATION';
  String query = '';
  int? busyId;

  static const limit = 20;

  @override
  void initState() {
    super.initState();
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
      final hasil = await ApiService.getRegistrations(
        token: token,
        status: status.isEmpty ? null : status,
        q: query,
        page: tambah ? page + 1 : 1,
        limit: limit,
      );
      if (!mounted) return;
      setState(() {
        items = tambah ? [...items, ...hasil.items] : hasil.items;
        counts = hasil.counts;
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

  void ubahFilter(String value) {
    if (status == value) return;
    setState(() {
      status = value;
      items = [];
    });
    muat();
  }

  void cari() {
    final kata = cariController.text.trim();
    if (kata == query) return;
    setState(() {
      query = kata;
      items = [];
    });
    muat();
  }

  Future<void> setujui(RegistrationItem item) async {
    if (busyId != null) return;
    final hasil = await dialogSetujuiRegistrasi(context, item: item);
    if (!hasil.confirmed || !mounted) return;

    await _jalankan(
      item.id,
      () => ApiService.approveRegistration(
        id: item.id,
        token: AuthService.instance.token!,
        nim: hasil.nim,
        programStudi: hasil.programStudi,
      ),
      sukses: 'Pendaftaran ${item.nama} disetujui.',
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
        token: AuthService.instance.token!,
        alasan: hasil.alasan,
      ),
      sukses: 'Pendaftaran ${item.nama} ditolak.',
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
    final adaLagi = items.length < total;

    return Scaffold(
      backgroundColor: warnaBg,
      appBar: AppBar(
        backgroundColor: warnaCard,
        foregroundColor: Colors.white,
        title: const Text('Verifikasi Pendaftaran'),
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
                _chip(
                  'Menunggu',
                  'PENDING_VERIFICATION',
                  counts['PENDING_VERIFICATION'],
                ),
                _chip('Aktif', 'ACTIVE', counts['ACTIVE']),
                _chip('Ditolak', 'REJECTED', counts['REJECTED']),
                _chip('Semua', '', null),
              ],
            ),
            const SizedBox(height: 16),
            if (isLoading)
              const LoadingState(label: 'Memuat data pendaftaran...')
            else if (errorMessage != null)
              ErrorState(message: errorMessage!, onRetry: () => muat())
            else ...[
              Text(
                '$total pendaftar ditemukan',
                style: const TextStyle(color: warnaMuted, fontSize: 12),
              ),
              const SizedBox(height: 10),
              if (items.isEmpty)
                EmptyState(
                  title: status == 'PENDING_VERIFICATION'
                      ? 'Tidak ada pendaftar menunggu'
                      : 'Tidak ada data',
                  message: 'Belum ada pendaftar yang sesuai filter ini.',
                  icon: Icons.verified_user_outlined,
                )
              else
                ...items.map(_kartuRegistrasi),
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

  Widget _chip(String label, String value, int? jumlah) {
    final teks = jumlah == null ? label : '$label ($jumlah)';
    return ChoiceChip(
      label: Text(teks),
      selected: status == value,
      selectedColor: const Color(0xFF49358A),
      backgroundColor: const Color(0xFF171A30),
      onSelected: (_) => ubahFilter(value),
    );
  }

  Widget _kartuRegistrasi(RegistrationItem item) {
    final warna = warnaStatusAkun(item.status);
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
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                StatusBadge(label: item.statusLabel, color: warna),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              item.email,
              style: const TextStyle(color: warnaMuted, fontSize: 12),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                StatusBadge(
                  label: 'NIM: ${item.nimClaim ?? '-'}',
                  color: warnaMuted,
                ),
                StatusBadge(
                  label: item.programStudiClaim ?? 'Prodi belum diisi',
                  color: warnaMuted,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Daftar ${formatTanggalWaktu(item.createdAt)}',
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
                  item.rejectReason!,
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
          ],
        ),
      ),
    );
  }
}

import 'dart:convert';
import 'dart:typed_data';

import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';

import '../models/dashboard.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../utils/format.dart';
import '../widgets/dashboard_ui.dart';
import '../widgets/pemetaan_angkatan_section.dart';

class PemetaanPage extends StatefulWidget {
  const PemetaanPage({super.key});

  @override
  State<PemetaanPage> createState() => _PemetaanPageState();
}

class _PemetaanPageState extends State<PemetaanPage> {
  PemetaanData? data;
  bool isLoading = true;
  bool mengekspor = false;
  String? errorMessage;

  @override
  void initState() {
    super.initState();
    muat();
  }

  void _snack(String pesan, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(pesan),
        backgroundColor: error ? const Color(0xFFB34040) : Colors.green,
      ),
    );
  }

  Future<void> _eksporCsv() async {
    final hasil = data;
    if (hasil == null || hasil.totalMahasiswa == 0) {
      _snack('Tidak ada data pemetaan untuk diekspor.', error: true);
      return;
    }

    setState(() => mengekspor = true);
    try {
      final baris = <List<String>>[
        ['Peminatan', 'Jumlah Mahasiswa', 'Persentase dari total'],
        ...hasil.data.map(
          (item) => [
            item.peminatan ?? 'Belum memilih',
            '${item.total}',
            formatPersen(item.total, hasil.totalMahasiswa),
          ],
        ),
        ['TOTAL', '${hasil.totalMahasiswa}', '100%'],
      ];
      final csv =
          '\uFEFF${baris.map((row) => row.map((cell) => '"${cell.replaceAll('"', '""')}"').join(',')).join('\r\n')}';
      final bytes = Uint8List.fromList(utf8.encode(csv));
      final tanggal = DateTime.now().toIso8601String().substring(0, 10);
      final lokasi = await FileSaver.instance.saveFile(
        name: 'pemetaan-peminatan-$tanggal',
        bytes: bytes,
        fileExtension: 'csv',
        mimeType: MimeType.csv,
      );
      _snack(
        lokasi.trim().isEmpty
            ? 'CSV pemetaan berhasil dibuat.'
            : 'CSV pemetaan disimpan: $lokasi',
      );
    } catch (e) {
      _snack(
        e is ApiException
            ? e.message
            : 'Gagal mengekspor CSV: ${ApiService.pesanRamah(e)}',
        error: true,
      );
    } finally {
      if (mounted) setState(() => mengekspor = false);
    }
  }

  Future<void> muat() async {
    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {
      final hasil = await ApiService.getPemetaan(
        token: AuthService.instance.token,
      );
      if (!mounted) return;
      setState(() {
        data = hasil;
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: warnaBg,
      appBar: AppBar(
        backgroundColor: warnaCard,
        foregroundColor: Colors.white,
        title: const Text('Pemetaan Peminatan'),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: isLoading ? null : muat,
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Ekspor CSV',
            onPressed: isLoading || mengekspor || data == null
                ? null
                : _eksporCsv,
            icon: mengekspor
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.download_outlined),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: muat,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          children: [
            if (isLoading)
              const LoadingState(label: 'Memuat pemetaan peminatan...')
            else if (errorMessage != null)
              ErrorState(message: errorMessage!, onRetry: muat)
            else if (data != null) ...[
              StatGrid(
                children: [
                  StatTile(
                    label: 'Total mahasiswa',
                    value: formatAngka(data!.totalMahasiswa),
                    icon: Icons.groups_outlined,
                    accent: warnaAccent,
                  ),
                  StatTile(
                    label: 'Sudah memilih',
                    value: formatAngka(data!.totalMemilihValid),
                    icon: Icons.how_to_vote_outlined,
                    accent: const Color(0xFF4ADE80),
                    caption: formatPersen(
                      data!.totalMemilihValid,
                      data!.totalMahasiswa,
                    ),
                  ),
                  StatTile(
                    label: 'Belum memilih',
                    value: formatAngka(data!.totalBelumMemilih),
                    icon: Icons.pending_actions_outlined,
                    accent: const Color(0xFFFBBF24),
                  ),
                  if (data!.totalLainnya > 0)
                    StatTile(
                      label: 'Data lama',
                      value: formatAngka(data!.totalLainnya),
                      icon: Icons.history_toggle_off_outlined,
                      accent: warnaMuted,
                      caption: 'Peminatan lama di luar BI/SA',
                    ),
                ],
              ),
              const SizedBox(height: 20),
              const SectionTitle(
                title: 'Sebaran peminatan',
                subtitle: 'Distribusi mahasiswa pada peminatan resmi.',
              ),
              AppCard(
                child: Column(
                  children: [
                    MiniProgress(
                      label: 'Business Intelligence',
                      value: data!.totalBi,
                      total: data!.totalMahasiswa,
                      color: warnaAccent,
                    ),
                    MiniProgress(
                      label: 'Smart Agriculture',
                      value: data!.totalSa,
                      total: data!.totalMahasiswa,
                      color: warnaSa,
                    ),
                    MiniProgress(
                      label: 'Belum memilih',
                      value: data!.totalBelumMemilih,
                      total: data!.totalMahasiswa,
                      color: const Color(0xFFFBBF24),
                    ),
                  ],
                ),
              ),
              if (data!.peminatanLainnya.isNotEmpty) ...[
                const SizedBox(height: 20),
                const SectionTitle(
                  title: 'Data peminatan lama',
                  subtitle: 'Nilai di luar BI/SA tidak digabungkan ke kategori mana pun.',
                ),
                _kartuDataLama(),
              ],
              const SizedBox(height: 20),
              PemetaanAngkatanSection(
                data: data,
                isLoading: false,
                errorMessage: null,
                onRetry: muat,
              ),
              const SizedBox(height: 24),
              const SectionTitle(
                title: 'Rincian per angkatan',
                subtitle: 'Angkatan diturunkan dari NIM; data lama ditampilkan terpisah.',
              ),
              if (data!.byAngkatan.isEmpty)
                const EmptyState(
                  title: 'Belum ada data angkatan',
                  message: 'Data akan tampil setelah NIM mahasiswa terisi.',
                  icon: Icons.calendar_month_outlined,
                )
              else
                ...data!.byAngkatan.map(_kartuAngkatan),
            ],
          ],
        ),
      ),
    );
  }

  Widget _kartuDataLama() {
    final items = data?.peminatanLainnya ?? const <PeminatanTotal>[];

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const InfoBanner(
            text:
                'Kategori ini berisi data peminatan lama. Nilainya tidak '
                'dihitung sebagai BI, SA, atau Belum memilih, tetapi tetap '
                'termasuk dalam total mahasiswa.',
            icon: Icons.history_toggle_off_outlined,
            color: Color(0xFFFBBF24),
          ),
          const SizedBox(height: 14),
          ...items.map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  const Icon(Icons.label_outline, color: warnaMuted, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      item.peminatan ?? '-',
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ),
                  StatusBadge(
                    label: '${item.total} mahasiswa',
                    color: warnaMuted,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _kartuAngkatan(AngkatanStat item) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Angkatan ${item.angkatan}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                StatusBadge(
                  label: '${item.totalMahasiswa} mahasiswa',
                  color: warnaAccent,
                ),
              ],
            ),
            const SizedBox(height: 14),
            MiniProgress(
              label: 'Business Intelligence',
              value: item.bi,
              total: item.totalMahasiswa,
              color: warnaAccent,
            ),
            MiniProgress(
              label: 'Smart Agriculture',
              value: item.sa,
              total: item.totalMahasiswa,
              color: warnaSa,
            ),
            MiniProgress(
              label: 'Belum memilih',
              value: item.belumMemilih,
              total: item.totalMahasiswa,
              color: const Color(0xFFFBBF24),
            ),
            if (item.lainnya > 0)
              MiniProgress(
                label: 'Data lama',
                value: item.lainnya,
                total: item.totalMahasiswa,
                color: warnaMuted,
              ),
          ],
        ),
      ),
    );
  }
}

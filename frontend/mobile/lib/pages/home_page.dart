import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../models/dashboard.dart';
import '../models/skripsi.dart';
import '../services/api_service.dart';
import '../utils/format.dart';
import '../widgets/dashboard_ui.dart';
import '../widgets/peminatan_bar_chart.dart';
import '../widgets/pemetaan_angkatan_section.dart';

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.onKatalog,
    required this.onLogin,
    this.client,
  });

  final VoidCallback onKatalog;
  final VoidCallback onLogin;

  /// Klien HTTP opsional untuk pengujian. Di aplikasi, nilai ini `null`
  /// sehingga [ApiService] memakai klien bawaan.
  final http.Client? client;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<Skripsi> skripsi = [];
  PemetaanData? pemetaan;

  bool memuatSkripsi = true;
  bool memuatPemetaan = true;
  String? errorSkripsi;
  String? errorPemetaan;

  @override
  void initState() {
    super.initState();
    muatSemua();
  }

  Future<void> muatSemua() async {
    await Future.wait([muatSkripsi(), muatPemetaan()]);
  }

  Future<void> muatSkripsi() async {
    if (mounted) {
      setState(() {
        memuatSkripsi = true;
        errorSkripsi = null;
      });
    }

    try {
      final data = await ApiService.getSkripsi(client: widget.client);
      if (!mounted) return;
      setState(() {
        skripsi = data;
        memuatSkripsi = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        errorSkripsi = e is ApiException ? e.message : ApiService.pesanRamah(e);
        memuatSkripsi = false;
      });
    }
  }

  Future<void> muatPemetaan() async {
    if (mounted) {
      setState(() {
        memuatPemetaan = true;
        errorPemetaan = null;
      });
    }

    try {
      final data = await ApiService.getPemetaan(client: widget.client);
      if (!mounted) return;
      setState(() {
        pemetaan = data;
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

  /// Endpoint publik hanya mengembalikan skripsi disetujui, tetapi filter ini
  /// dipertahankan agar statistik tetap sama dengan halaman Beranda web bila
  /// server mengirim status lain.
  List<Skripsi> get _skripsiDisetujui =>
      skripsi.where((item) => item.status == 'disetujui').toList();

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: muatSemua,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        children: [
          _hero(),
          const SizedBox(height: 26),
          const SectionTitle(
            title: 'Ringkasan repository',
            subtitle: 'Data publik skripsi dan peminatan Informatika UNIRA.',
          ),
          _ringkasanStatistik(),
          const SizedBox(height: 18),
          const SectionTitle(
            title: 'Pemetaan peminatan',
            subtitle:
                'Bandingkan jumlah mahasiswa Business Intelligence dan '
                'Smart Agriculture per angkatan.',
          ),
          PemetaanAngkatanSection(
            data: pemetaan,
            isLoading: memuatPemetaan,
            errorMessage: errorPemetaan,
            onRetry: muatPemetaan,
          ),
          const SizedBox(height: 28),
          const Text(
            'PEMINATAN INFORMATIKA',
            style: TextStyle(
              color: Color(0xFFA5A8C5),
              fontWeight: FontWeight.bold,
              letterSpacing: 1.5,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: peminatanCard(
                  'Business Intelligence',
                  Icons.psychology_outlined,
                  const Color(0xFFB39AFF),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: peminatanCard(
                  'Smart Agriculture',
                  Icons.eco_outlined,
                  const Color(0xFF48D5EF),
                ),
              ),
            ],
          ),
          const SizedBox(height: 28),
          const Text(
            'ALUR KERJA',
            style: TextStyle(
              color: Color(0xFFA5A8C5),
              fontWeight: FontWeight.bold,
              letterSpacing: 2,
            ),
          ),
          const SizedBox(height: 16),
          alurCard(
            '01',
            'Sumber data',
            'Skripsi, peminatan, dan angkatan dari prodi.',
            Icons.menu_book_outlined,
          ),
          alurCard(
            '02',
            'Kurasi & validasi',
            'Diverifikasi Kaprodi sebelum dipublikasikan.',
            Icons.verified_user_outlined,
          ),
          alurCard(
            '03',
            'Repository pintar',
            'Telusuri abstrak, peminatan, dan akses PDF.',
            Icons.layers_outlined,
          ),
        ],
      ),
    );
  }

  Widget _ringkasanStatistik() {
    if (memuatSkripsi) {
      return const AppCard(
        child: LoadingState(label: 'Memuat ringkasan repository...'),
      );
    }

    if (errorSkripsi != null) {
      return ErrorState(message: errorSkripsi!, onRetry: muatSkripsi);
    }

    final data = _skripsiDisetujui;
    final jumlahBi = data
        .where((item) => item.peminatan == PemetaanData.businessIntelligence)
        .length;
    final jumlahSa = data
        .where((item) => item.peminatan == PemetaanData.smartAgriculture)
        .length;
    final tahunTerbaru = data.isEmpty
        ? null
        : data.map((item) => item.tahun).reduce((a, b) => a > b ? a : b);

    return Column(
      children: [
        StatGrid(
          children: [
            StatTile(
              label: 'Total skripsi',
              value: formatAngka(data.length),
              icon: Icons.library_books_outlined,
              accent: warnaAccent,
              caption: 'Karya terverifikasi',
              onTap: widget.onKatalog,
            ),
            StatTile(
              label: 'Business Intelligence',
              value: formatAngka(jumlahBi),
              icon: Icons.psychology_outlined,
              accent: warnaGrafikBi,
              caption: 'Skripsi terpublikasi',
            ),
            StatTile(
              label: 'Smart Agriculture',
              value: formatAngka(jumlahSa),
              icon: Icons.eco_outlined,
              accent: warnaSa,
              caption: 'Skripsi terpublikasi',
            ),
            StatTile(
              label: 'Tahun terbaru',
              value: tahunTerbaru?.toString() ?? '—',
              icon: Icons.calendar_month_outlined,
              accent: const Color(0xFFFBBF24),
              caption: 'Publikasi terakhir',
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: widget.onKatalog,
            icon: const Icon(Icons.search, size: 18),
            label: const Text('Telusuri katalog lengkap'),
          ),
        ),
      ],
    );
  }

  Widget _hero() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF101225), Color(0xFF392574), Color(0xFF12384A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'REPOSITORY SKRIPSI • FT UNIRA',
            style: TextStyle(
              color: Color(0xFFA5A8C5),
              fontSize: 12,
              letterSpacing: 2,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 24),
          const Text.rich(
            TextSpan(
              style: TextStyle(
                fontSize: 36,
                fontWeight: FontWeight.bold,
                color: Colors.white,
                height: 1.2,
              ),
              children: [
                TextSpan(text: 'Jejaki karya,\ntemukan '),
                TextSpan(
                  text: 'arah ',
                  style: TextStyle(color: Color(0xFF48D5EF)),
                ),
                TextSpan(text: 'riset.'),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Telusuri repository skripsi Informatika UNIRA, '
            'pahami sebaran peminatan Business Intelligence '
            'dan Smart Agriculture, lalu mulai langkah risetmu '
            'dengan referensi yang tepat.',
            style: TextStyle(
              color: Color(0xFFA5A8C5),
              fontSize: 15,
              height: 1.6,
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: widget.onKatalog,
              icon: const Icon(Icons.library_books_outlined),
              label: const Text('Jelajahi Katalog'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFF1F2FF),
                foregroundColor: const Color(0xFF101225),
                padding: const EdgeInsets.all(18),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: widget.onLogin,
              icon: const Icon(Icons.login),
              label: const Text('Masuk ke akun'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                padding: const EdgeInsets.all(18),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget peminatanCard(String judul, IconData icon, Color warna) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: warna.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: warna.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Icon(icon, color: warna, size: 32),
          const SizedBox(height: 12),
          Text(
            judul,
            textAlign: TextAlign.center,
            style: TextStyle(color: warna, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  Widget alurCard(String nomor, String judul, String deskripsi, IconData icon) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF14162B),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF30334A)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF8054ED), Color(0xFF237AD9)],
              ),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: Colors.white),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'LANGKAH $nomor',
                  style: const TextStyle(
                    color: Color(0xFFA5A8C5),
                    fontSize: 11,
                    letterSpacing: 2,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  judul,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  deskripsi,
                  style: const TextStyle(color: Color(0xFFA5A8C5)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

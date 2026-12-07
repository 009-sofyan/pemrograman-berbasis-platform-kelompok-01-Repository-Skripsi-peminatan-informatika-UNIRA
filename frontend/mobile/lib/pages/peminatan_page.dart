import 'package:flutter/material.dart';

import '../models/peminatan.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../utils/dialog_keputusan.dart';
import '../widgets/dashboard_ui.dart';

class PeminatanPage extends StatefulWidget {
  const PeminatanPage({super.key});

  @override
  State<PeminatanPage> createState() => _PeminatanPageState();
}

class _PeminatanPageState extends State<PeminatanPage> {
  PeminatanSaya? data;
  bool isLoading = true;
  bool menyimpan = false;
  String? errorMessage;
  String? pilihan;

  static const bi = 'Business Intelligence';
  static const sa = 'Smart Agriculture';

  @override
  void initState() {
    super.initState();
    muat();
  }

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
      final hasil = await ApiService.getPeminatanSaya(token: token);
      if (!mounted) return;
      setState(() {
        data = hasil;
        pilihan = hasil.peminatan;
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

  Future<void> simpan() async {
    final token = AuthService.instance.token;
    if (token == null || pilihan == null || menyimpan) return;

    final yakin = await konfirmasiAksi(
      context,
      title: 'Kunci pilihan peminatan?',
      message: 'Peminatan hanya dapat dipilih satu kali dan tidak dapat '
          'diubah sendiri setelah disimpan. Pilih "$pilihan"?',
      confirmLabel: 'Ya, simpan',
    );
    if (!yakin || !mounted) return;

    setState(() => menyimpan = true);
    try {
      await ApiService.pilihPeminatan(token: token, peminatan: pilihan!);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Peminatan berhasil disimpan.'),
          backgroundColor: Colors.green,
        ),
      );
      await muat();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e is ApiException ? e.message : ApiService.pesanRamah(e)),
          backgroundColor: const Color(0xFFB34040),
        ),
      );
    } finally {
      if (mounted) setState(() => menyimpan = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: warnaBg,
      appBar: AppBar(
        backgroundColor: warnaCard,
        foregroundColor: Colors.white,
        title: const Text('Peminatan Saya'),
      ),
      body: RefreshIndicator(
        onRefresh: muat,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          children: [
            if (isLoading)
              const LoadingState(label: 'Memuat data peminatan...')
            else if (errorMessage != null)
              ErrorState(message: errorMessage!, onRetry: muat)
            else if (data != null) ...[
              AppCard(
                child: Column(
                  children: [
                    InfoRow(
                      icon: Icons.badge_outlined,
                      label: 'NIM',
                      value: data!.nim,
                    ),
                    InfoRow(
                      icon: Icons.school_outlined,
                      label: 'Program Studi',
                      value: data!.programStudi,
                    ),
                    InfoRow(
                      icon: Icons.category_outlined,
                      label: 'Peminatan',
                      value: data!.label,
                      valueColor:
                          data!.sudahMemilih ? warnaAccent : warnaMuted,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              if (data!.sudahMemilih) _sudahMemilih() else _pilihPeminatan(),
            ],
          ],
        ),
      ),
    );
  }

  Widget _sudahMemilih() {
    final warna = data!.peminatan == sa ? warnaSa : warnaAccent;
    final icon = data!.peminatan == sa
        ? Icons.eco_outlined
        : Icons.psychology_outlined;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle(
          title: 'Peminatan risetmu',
          subtitle: 'Pilihan ini menjadi dasar penempatan topik skripsi.',
        ),
        AppCard(
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: warna.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: warna, size: 42),
              ),
              const SizedBox(height: 16),
              Text(
                data!.peminatan!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Peminatan sudah dikunci dan tidak dapat diubah sendiri.',
                textAlign: TextAlign.center,
                style: TextStyle(color: warnaMuted, height: 1.5),
              ),
              const SizedBox(height: 16),
              const InfoBanner(
                text: 'Jika terjadi kesalahan data, hubungi Tendik untuk '
                    'melakukan pembaruan data akademik.',
                icon: Icons.lock_outline,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _pilihPeminatan() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle(
          title: 'Pilih peminatan',
          subtitle: 'Pilih satu bidang yang paling sesuai dengan arah risetmu.',
        ),
        _kartuPilihan(
          nilai: bi,
          judul: 'Business Intelligence',
          deskripsi:
              'Analitik data, sistem pendukung keputusan, dan optimasi proses bisnis.',
          icon: Icons.psychology_outlined,
          warna: warnaAccent,
        ),
        const SizedBox(height: 12),
        _kartuPilihan(
          nilai: sa,
          judul: 'Smart Agriculture',
          deskripsi:
              'Teknologi pertanian presisi, sensor, dan pengolahan data lahan.',
          icon: Icons.eco_outlined,
          warna: warnaSa,
        ),
        const SizedBox(height: 16),
        const InfoBanner(
          text: 'Pilihan hanya dapat disimpan sekali. Pastikan kamu sudah yakin '
              'sebelum menekan tombol simpan.',
          icon: Icons.warning_amber_outlined,
          color: Color(0xFFFBBF24),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: FilledButton.icon(
            onPressed: pilihan == null || menyimpan ? null : simpan,
            style: FilledButton.styleFrom(backgroundColor: warnaPrimary),
            icon: menyimpan
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.save_outlined),
            label: Text(menyimpan ? 'Menyimpan...' : 'Simpan Peminatan'),
          ),
        ),
      ],
    );
  }

  Widget _kartuPilihan({
    required String nilai,
    required String judul,
    required String deskripsi,
    required IconData icon,
    required Color warna,
  }) {
    final dipilih = pilihan == nilai;

    return AppCard(
      onTap: menyimpan
          ? null
          : () {
              setState(() => pilihan = nilai);
            },
      borderColor: dipilih ? warna : warnaBorder,
      color: dipilih ? warna.withValues(alpha: 0.08) : warnaCard,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: warna.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: warna, size: 26),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  judul,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  deskripsi,
                  style: const TextStyle(
                    color: warnaMuted,
                    fontSize: 13,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(
            dipilih ? Icons.check_circle : Icons.circle_outlined,
            color: dipilih ? warna : warnaMuted,
          ),
        ],
      ),
    );
  }
}

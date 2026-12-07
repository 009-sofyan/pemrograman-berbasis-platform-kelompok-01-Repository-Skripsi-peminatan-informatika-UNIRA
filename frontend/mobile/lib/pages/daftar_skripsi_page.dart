import 'package:flutter/material.dart';

import '../models/skripsi.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../widgets/dashboard_ui.dart';
import '../widgets/pengajuan_card.dart';

/// Daftar skripsi yang bisa diakses sesuai role, dengan filter status awal.
class DaftarSkripsiPage extends StatefulWidget {
  const DaftarSkripsiPage({super.key, this.initialStatus});

  final String? initialStatus;

  @override
  State<DaftarSkripsiPage> createState() => _DaftarSkripsiPageState();
}

class _DaftarSkripsiPageState extends State<DaftarSkripsiPage> {
  static const _statuses = ['draft', 'diajukan', 'disetujui', 'ditolak'];

  late String status;
  List<Skripsi> semua = [];
  bool isLoading = true;
  String? errorMessage;
  String pencarian = '';
  String angkatanFilter = 'semua';
  final cariController = TextEditingController();

  @override
  void initState() {
    super.initState();
    status = widget.initialStatus ?? '';
    muat();
  }

  @override
  void dispose() {
    cariController.dispose();
    super.dispose();
  }

  Future<void> muat() async {
    final auth = AuthService.instance;
    final token = auth.token;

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
      final hasil = await ApiService.getSkripsiList(token: token);
      if (!mounted) return;
      setState(() {
        semua = hasil;
        isLoading = false;
      });
    } on UnauthorizedException catch (e) {
      await auth.logout();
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

  List<String> get daftarAngkatan {
    final nilai = semua.map((item) => _angkatanDariNim(item.nim)).toSet();
    return nilai.where((a) => a.isNotEmpty).toList()
      ..sort((a, b) => b.compareTo(a));
  }

  String _angkatanDariNim(String? nim) {
    final value = (nim ?? '').trim();
    final penuh = RegExp(r'^(20\d{2})').firstMatch(value);
    if (penuh != null) return penuh.group(1)!;
    final pendek = RegExp(r'^(\d{2})').firstMatch(value);
    if (pendek != null) return '20${pendek.group(1)!}';
    return '';
  }

  List<Skripsi> get tampil {
    final kata = pencarian.trim().toLowerCase();
    return semua.where((item) {
      if (status.isNotEmpty && item.status != status) return false;
      if (angkatanFilter != 'semua' &&
          _angkatanDariNim(item.nim) != angkatanFilter) {
        return false;
      }
      if (kata.isEmpty) return true;
      return item.judul.toLowerCase().contains(kata) ||
          item.namaMahasiswa.toLowerCase().contains(kata) ||
          (item.nim ?? '').toLowerCase().contains(kata);
    }).toList();
  }

  String get judul =>
      status.isEmpty ? 'Semua Skripsi' : 'Skripsi ${labelStatusSkripsi(status)}';

  @override
  Widget build(BuildContext context) {
    final role = AuthService.instance.role;
    final mahasiswa = role == 'mahasiswa';

    return Scaffold(
      backgroundColor: warnaBg,
      appBar: AppBar(
        backgroundColor: warnaCard,
        foregroundColor: Colors.white,
        leading: IconButton(
          tooltip: 'Kembali ke dashboard',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back),
        ),
        title: Text(judul),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: isLoading ? null : muat,
            icon: const Icon(Icons.refresh),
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
              const LoadingState(label: 'Memuat daftar skripsi...')
            else if (errorMessage != null)
              ErrorState(message: errorMessage!, onRetry: muat)
            else ...[
              InfoBanner(
                text: mahasiswa
                    ? 'Statistik dashboard bersifat global. Daftar ini hanya '
                        'memuat pengajuan milikmu dan skripsi yang sudah '
                        'disetujui sesuai hak akses akun.'
                    : 'Kamu dapat melihat seluruh pengajuan skripsi sesuai '
                        'hak akses ${labelRole(role)}.',
                icon: Icons.lock_outline,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: cariController,
                onChanged: (value) => setState(() => pencarian = value),
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'Cari judul, nama, atau NIM...',
                  prefixIcon: const Icon(Icons.search),
                  filled: true,
                  fillColor: const Color(0xFF171A30),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: ValueKey('angkatan-skripsi-$angkatanFilter'),
                initialValue: daftarAngkatan.contains(angkatanFilter)
                    ? angkatanFilter
                    : 'semua',
                isExpanded: true,
                dropdownColor: warnaCard,
                decoration: InputDecoration(
                  labelText: 'Filter angkatan',
                  filled: true,
                  fillColor: const Color(0xFF171A30),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                items: [
                  const DropdownMenuItem(
                    value: 'semua',
                    child: Text('Semua angkatan'),
                  ),
                  ...daftarAngkatan.map(
                    (angkatan) => DropdownMenuItem(
                      value: angkatan,
                      child: Text('Angkatan $angkatan'),
                    ),
                  ),
                ],
                onChanged: (value) =>
                    setState(() => angkatanFilter = value ?? 'semua'),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _chipStatus('Semua', ''),
                  ..._statuses.map(
                    (item) => _chipStatus(
                      labelStatusSkripsi(item),
                      item,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                '${tampil.length} skripsi ditemukan',
                style: const TextStyle(color: warnaMuted),
              ),
              const SizedBox(height: 12),
              if (tampil.isEmpty)
                EmptyState(
                  title: 'Tidak ada skripsi',
                  message: 'Belum ada data yang sesuai dengan status ini dan '
                      'hak akses akun kamu.',
                  icon: Icons.menu_book_outlined,
                )
              else
                ...tampil.map((item) => PengajuanCard(skripsi: item)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _chipStatus(String label, String value) {
    return ChoiceChip(
      label: Text(label),
      selected: status == value,
      selectedColor: const Color(0xFF49358A),
      backgroundColor: const Color(0xFF171A30),
      onSelected: (_) {
        setState(() {
          status = value;
        });
      },
    );
  }
}

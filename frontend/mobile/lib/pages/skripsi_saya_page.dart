import 'package:flutter/material.dart';

import '../models/skripsi.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../utils/pdf_helper.dart';

/// Halaman status pengajuan skripsi milik mahasiswa yang sedang login.
class SkripsiSayaPage extends StatefulWidget {
  const SkripsiSayaPage({super.key});

  @override
  State<SkripsiSayaPage> createState() => _SkripsiSayaPageState();
}

class _SkripsiSayaPageState extends State<SkripsiSayaPage> {
  bool isLoading = true;
  String? errorMessage;
  Skripsi? skripsi;

  @override
  void initState() {
    super.initState();
    muat();
  }

  Future<void> muat() async {
    final auth = AuthService.instance;

    if (!auth.isLoggedIn) {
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
      final data = await ApiService.getMySkripsi(token: auth.token!);

      if (!mounted) return;

      setState(() {
        skripsi = data;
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0C0E20),
      appBar: AppBar(
        backgroundColor: const Color(0xFF14162B),
        foregroundColor: Colors.white,
        title: const Text('Skripsi Saya'),
      ),
      body: RefreshIndicator(
        onRefresh: muat,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          children: [
            if (isLoading)
              const Padding(
                padding: EdgeInsets.only(top: 80),
                child: Center(
                  child: CircularProgressIndicator(),
                ),
              )
            else if (errorMessage != null)
              _pesanError()
            else if (skripsi == null)
              _pesanKosong()
            else
              _kartuPengajuan(skripsi!),
          ],
        ),
      ),
    );
  }

  Widget _pesanError() {
    return Column(
      children: [
        const SizedBox(height: 60),
        const Icon(
          Icons.cloud_off_outlined,
          size: 56,
          color: Color(0xFFA5A8C5),
        ),
        const SizedBox(height: 16),
        Text(
          errorMessage!,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Color(0xFFA5A8C5),
            height: 1.6,
          ),
        ),
        const SizedBox(height: 16),
        TextButton(
          onPressed: muat,
          child: const Text('Coba Lagi'),
        ),
      ],
    );
  }

  Widget _pesanKosong() {
    return Container(
      margin: const EdgeInsets.only(top: 40),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFF14162B),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFF30334A),
        ),
      ),
      child: const Column(
        children: [
          Icon(
            Icons.assignment_outlined,
            size: 56,
            color: Color(0xFFB39AFF),
          ),
          SizedBox(height: 16),
          Text(
            'Belum ada pengajuan skripsi.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 8),
          Text(
            'Pengajuan skripsi dapat dibuat melalui versi web.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Color(0xFFA5A8C5),
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _kartuPengajuan(Skripsi s) {
    final warna = _warnaStatus(s.status);
    final pdf = ApiService.pdfUrl(s);
    final cover = ApiService.assetUrl(s.coverUrl);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 6,
          ),
          decoration: BoxDecoration(
            color: warna.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            _labelStatus(s.status),
            style: TextStyle(
              color: warna,
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
        ),

        const SizedBox(height: 16),

        Text(
          s.judul,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
            height: 1.4,
          ),
        ),

        const SizedBox(height: 16),

        if (cover.isNotEmpty) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.network(
              cover,
              height: 200,
              width: double.infinity,
              fit: BoxFit.contain,
              loadingBuilder: (context, child, progress) {
                if (progress == null) return child;
                return const SizedBox(
                  height: 200,
                  child: Center(
                    child: CircularProgressIndicator(),
                  ),
                );
              },
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
          const SizedBox(height: 16),
        ],

        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: const Color(0xFF14162B),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: const Color(0xFF30334A),
            ),
          ),
          child: Column(
            children: [
              _informasi(
                Icons.person_outline,
                'Nama Mahasiswa',
                s.namaMahasiswa,
              ),
              if (s.nim != null)
                _informasi(Icons.badge_outlined, 'NIM', s.nim!),
              _informasi(
                Icons.school_outlined,
                'Program Studi',
                s.programStudi,
              ),
              _informasi(
                Icons.category_outlined,
                'Peminatan',
                s.peminatan,
              ),
              _informasi(
                Icons.calendar_today_outlined,
                'Tahun',
                s.tahun.toString(),
              ),
              if (s.submittedAt != null)
                _informasi(
                  Icons.send_outlined,
                  'Diajukan',
                  _formatTanggal(s.submittedAt),
                ),
              if (s.reviewerName != null)
                _informasi(
                  Icons.verified_user_outlined,
                  'Diverifikasi oleh',
                  s.reviewerName!,
                ),
            ],
          ),
        ),

        if ((s.rejectReason ?? '').isNotEmpty) ...[
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF48252F),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Alasan penolakan',
                  style: TextStyle(
                    color: Color(0xFFFFA0A0),
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  s.rejectReason!,
                  style: const TextStyle(
                    color: Color(0xFFFFC9C9),
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],

        if (pdf.isNotEmpty) ...[
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => bukaPdf(context, pdf),
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: const Text('Buka PDF Skripsi'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF8054ED),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],

        const SizedBox(height: 8),
      ],
    );
  }

  Widget _informasi(
    IconData icon,
    String label,
    String value,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            color: const Color(0xFFB39AFF),
            size: 22,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    color: Color(0xFFA5A8C5),
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Color _warnaStatus(String status) {
    switch (status) {
      case 'disetujui':
        return const Color(0xFF4ADE80);
      case 'diajukan':
        return const Color(0xFF60A5FA);
      case 'ditolak':
        return const Color(0xFFF87171);
      default:
        return const Color(0xFFA5A8C5);
    }
  }

  String _labelStatus(String status) {
    switch (status) {
      case 'disetujui':
        return 'DISETUJUI';
      case 'diajukan':
        return 'DIAJUKAN';
      case 'ditolak':
        return 'DITOLAK';
      case 'draft':
        return 'DRAFT';
      default:
        return status.isEmpty ? '-' : status.toUpperCase();
    }
  }

  String _formatTanggal(DateTime? tanggal) {
    if (tanggal == null) return '-';

    const bulan = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];

    final lokal = tanggal.toLocal();
    return '${lokal.day} ${bulan[lokal.month - 1]} ${lokal.year}';
  }
}

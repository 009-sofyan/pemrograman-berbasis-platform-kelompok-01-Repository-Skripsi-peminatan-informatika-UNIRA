
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/skripsi.dart';
import '../services/api_service.dart';

class DetailPage extends StatelessWidget {
  final Skripsi skripsi;

  const DetailPage({
    super.key,
    required this.skripsi,
  });

  @override
  Widget build(BuildContext context) {
    final cover = ApiService.assetUrl(skripsi.coverUrl);

    return Scaffold(
      backgroundColor: const Color(0xFF0C0E20),
      appBar: AppBar(
        backgroundColor: const Color(0xFF14162B),
        foregroundColor: Colors.white,
        title: const Text('Detail Skripsi'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: cover.isNotEmpty
                    ? Image.network(
                        cover,
                        height: 280,
                        fit: BoxFit.contain,
                        loadingBuilder: (context, child, progress) {
                          if (progress == null) return child;
                          return const SizedBox(
                            height: 280,
                            width: 200,
                            child: Center(
                              child: CircularProgressIndicator(),
                            ),
                          );
                        },
                        errorBuilder: (_, _, _) =>
                            coverKosong(),
                      )
                    : coverKosong(),
              ),
            ),

            const SizedBox(height: 24),

            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 8,
              ),
              decoration: BoxDecoration(
                color: const Color(0xFF202D45),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                skripsi.peminatan,
                style: const TextStyle(
                  color: Color(0xFF48D5EF),
                ),
              ),
            ),

            const SizedBox(height: 16),

            Text(
              skripsi.judul,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: Colors.white,
                height: 1.4,
              ),
            ),

            const SizedBox(height: 24),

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
                  informasi(
                    Icons.person_outline,
                    'Nama Mahasiswa',
                    skripsi.namaMahasiswa,
                  ),
                  informasi(
                    Icons.school_outlined,
                    'Program Studi',
                    skripsi.programStudi,
                  ),
                  informasi(
                    Icons.category_outlined,
                    'Peminatan',
                    skripsi.peminatan,
                  ),
                  informasi(
                    Icons.calendar_today_outlined,
                    'Tahun',
                    skripsi.tahun.toString(),
                  ),
                  informasi(
                    Icons.verified_outlined,
                    'Status',
                    skripsi.status,
                  ),
                ],
              ),
            ),

            if (ApiService.pdfUrl(skripsi).isNotEmpty) ...[
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () => _bukaPdf(context),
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

            const SizedBox(height: 24),

            const Text(
              'Abstrak',
              style: TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 12),

            Text(
              skripsi.abstrak,
              textAlign: TextAlign.justify,
              style: const TextStyle(
                color: Color(0xFFA5A8C5),
                fontSize: 15,
                height: 1.8,
              ),
            ),

            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  /// Membuka berkas PDF di aplikasi/browser bawaan perangkat.
  Future<void> _bukaPdf(BuildContext context) async {
    final url = ApiService.pdfUrl(skripsi);
    if (url.isEmpty) return;

    final messenger = ScaffoldMessenger.of(context);

    try {
      final berhasil = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );

      if (!berhasil) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Berkas PDF tidak dapat dibuka.'),
          ),
        );
      }
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Berkas PDF tidak dapat dibuka.'),
        ),
      );
    }
  }

  Widget informasi(
    IconData icon,
    String label,
    String value,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          Icon(
            icon,
            color: const Color(0xFFB39AFF),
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

  Widget coverKosong() {
    return Container(
      height: 280,
      width: 200,
      decoration: BoxDecoration(
        color: const Color(0xFF20233D),
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Icon(
        Icons.menu_book_outlined,
        size: 80,
        color: Color(0xFFB39AFF),
      ),
    );
  }
}

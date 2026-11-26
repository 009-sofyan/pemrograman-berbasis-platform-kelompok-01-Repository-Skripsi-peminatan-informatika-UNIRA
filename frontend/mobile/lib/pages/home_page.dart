
import 'package:flutter/material.dart';

class HomePage extends StatelessWidget {
  final VoidCallback onKatalog;
  final VoidCallback onLogin;

  const HomePage({
    super.key,
    required this.onKatalog,
    required this.onLogin,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [
                  Color(0xFF101225),
                  Color(0xFF392574),
                  Color(0xFF12384A),
                ],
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
                      TextSpan(
                        text: 'Jejaki karya,\ntemukan ',
                      ),
                      TextSpan(
                        text: 'arah ',
                        style: TextStyle(
                          color: Color(0xFF48D5EF),
                        ),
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
                    onPressed: onKatalog,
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
                    onPressed: onLogin,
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

  Widget peminatanCard(
    String judul,
    IconData icon,
    Color warna,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: warna.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: warna.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        children: [
          Icon(icon, color: warna, size: 32),
          const SizedBox(height: 12),
          Text(
            judul,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: warna,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget alurCard(
    String nomor,
    String judul,
    String deskripsi,
    IconData icon,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF14162B),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFF30334A),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [
                  Color(0xFF8054ED),
                  Color(0xFF237AD9),
                ],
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
                  style: const TextStyle(
                    color: Color(0xFFA5A8C5),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

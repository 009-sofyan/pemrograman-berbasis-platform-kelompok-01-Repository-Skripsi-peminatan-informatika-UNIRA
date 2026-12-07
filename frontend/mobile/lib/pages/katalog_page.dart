import 'package:flutter/material.dart';
import '../models/skripsi.dart';
import '../services/api_service.dart';
import 'detail_page.dart';

/// Katalog sebagai halaman mandiri (bukan tab), sehingga memiliki AppBar
/// dengan tombol kembali dan mendukung tombol back Android.
class KatalogScreen extends StatelessWidget {
  const KatalogScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0C0E20),
      appBar: AppBar(
        backgroundColor: const Color(0xFF14162B),
        foregroundColor: Colors.white,
        leading: IconButton(
          tooltip: 'Kembali ke dashboard',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back),
        ),
        title: const Text('Katalog Skripsi'),
      ),
      body: const SafeArea(child: KatalogPage()),
    );
  }
}

class KatalogPage extends StatefulWidget {
  const KatalogPage({super.key});

  @override
  State<KatalogPage> createState() => _KatalogPageState();
}

class _KatalogPageState extends State<KatalogPage> {
  List<Skripsi> daftarSkripsi = [];
  bool isLoading = true;
  String? errorMessage;

  String pencarian = '';
  String peminatan = 'Semua';
  String tahun = 'Semua';
  String urutan = 'Terbaru';

  @override
  void initState() {
    super.initState();
    ambilData();
  }

  Future<void> ambilData() async {
    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {
      final data = await ApiService.getSkripsi();

      if (!mounted) return;

      setState(() {
        daftarSkripsi = data;
        isLoading = false;

        // Kalau tahun yang sedang dipilih sudah tidak ada di data terbaru,
        // kembalikan filter ke "Semua" agar tidak menampilkan hasil kosong.
        final tahunTersedia = data.map((item) => item.tahun.toString());
        if (tahun != 'Semua' && !tahunTersedia.contains(tahun)) {
          tahun = 'Semua';
        }
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        errorMessage = e is ApiException
            ? e.message
            : ApiService.pesanRamah(e);
        isLoading = false;
      });
    }
  }

  List<Skripsi> get hasilFilter {
    final hasil = daftarSkripsi.where((item) {
      final kata = pencarian.toLowerCase();

      final cocokPencarian =
          item.judul.toLowerCase().contains(kata) ||
          item.namaMahasiswa.toLowerCase().contains(kata);

      final cocokPeminatan =
          peminatan == 'Semua' ||
          item.peminatan == peminatan;

      final cocokTahun =
          tahun == 'Semua' ||
          item.tahun.toString() == tahun;

      return cocokPencarian &&
          cocokPeminatan &&
          cocokTahun;
    }).toList();

    final terlama = urutan == 'Terlama';

    hasil.sort((a, b) {
      // "Terbaru"/"Terlama" mengikuti tahun terbit, lalu id sebagai
      // penentu urutan untuk tahun yang sama.
      final byTahun = a.tahun.compareTo(b.tahun);
      if (byTahun != 0) {
        return terlama ? byTahun : -byTahun;
      }

      final byId = a.id.compareTo(b.id);
      return terlama ? byId : -byId;
    });

    return hasil;
  }

  @override
  Widget build(BuildContext context) {
    final tahunTersedia = daftarSkripsi
        .map((item) => item.tahun)
        .where((nilai) => nilai > 0)
        .toSet()
        .toList()
      ..sort((a, b) => b.compareTo(a));

    final daftarTahun = <String>[
      'Semua',
      ...tahunTersedia.map((tahun) => tahun.toString()),
    ];

    final daftar = hasilFilter;

    return RefreshIndicator(
      onRefresh: ambilData,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'REPOSITORY SKRIPSI',
            style: TextStyle(
              color: Color(0xFFB39AFF),
              letterSpacing: 2,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Katalog Skripsi',
            style: TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Temukan referensi penelitian berdasarkan '
            'judul, penulis, peminatan, dan tahun.',
            style: TextStyle(
              color: Color(0xFFA5A8C5),
              height: 1.5,
            ),
          ),
          const SizedBox(height: 24),

          // Pencarian
          TextField(
            onChanged: (value) {
              setState(() {
                pencarian = value;
              });
            },
            decoration: InputDecoration(
              hintText: 'Cari judul atau nama mahasiswa...',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: const Color(0xFF171A30),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),

          const SizedBox(height: 16),

          // Filter peminatan
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              filterChip('Semua', 'Semua'),
              filterChip('BI', 'Business Intelligence'),
              filterChip('SA', 'Smart Agriculture'),
            ],
          ),

          const SizedBox(height: 16),

          // Filter tahun dan urutan
          Row(
            children: [
              Expanded(
                child: dropdownFilter(
                  'Tahun',
                  daftarTahun.contains(tahun)
                      ? tahun
                      : 'Semua',
                  daftarTahun,
                  (value) {
                    setState(() {
                      tahun = value!;
                    });
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: dropdownFilter(
                  'Urutan',
                  urutan,
                  ['Terbaru', 'Terlama'],
                  (value) {
                    setState(() {
                      urutan = value!;
                    });
                  },
                ),
              ),
            ],
          ),

          const SizedBox(height: 24),

          if (isLoading)
            const Center(
              child: CircularProgressIndicator(),
            )
          else if (errorMessage != null)
            Column(
              children: [
                Text(
                  errorMessage!,
                  textAlign: TextAlign.center,
                ),
                TextButton(
                  onPressed: ambilData,
                  child: const Text('Coba Lagi'),
                ),
              ],
            )
          else ...[
            Text(
              '${daftar.length} skripsi ditemukan',
              style: const TextStyle(
                color: Color(0xFFA5A8C5),
              ),
            ),
            const SizedBox(height: 16),

            if (daftar.isEmpty)
              const Center(
                child: Text('Data skripsi tidak ditemukan.'),
              ),

            ...daftar.map(kartuSkripsi),
          ],
        ],
      ),
    );
  }

  Widget filterChip(String label, String value) {
    return ChoiceChip(
      label: Text(label),
      selected: peminatan == value,
      selectedColor: const Color(0xFF49358A),
      backgroundColor: const Color(0xFF171A30),
      onSelected: (_) {
        setState(() {
          peminatan = value;
        });
      },
    );
  }

  Widget dropdownFilter(
    String label,
    String value,
    List<String> items,
    ValueChanged<String?> onChanged,
  ) {
    return DropdownButtonFormField<String>(
      // Key memaksa dropdown membangun ulang saat nilai berubah, sehingga
      // tampilan selalu sinkron dengan state filter.
      key: ValueKey('$label-$value'),
      initialValue: value,
      isExpanded: true,
      dropdownColor: const Color(0xFF171A30),
      decoration: InputDecoration(
        labelText: label,
        filled: true,
        fillColor: const Color(0xFF171A30),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
      items: items.map((item) {
        return DropdownMenuItem(
          value: item,
          child: Text(item),
        );
      }).toList(),
      onChanged: onChanged,
    );
  }

  Widget kartuSkripsi(Skripsi skripsi) {
    final warna = skripsi.peminatan == 'Smart Agriculture'
        ? const Color(0xFF48D5EF)
        : const Color(0xFFB39AFF);

    final cover = ApiService.assetUrl(skripsi.coverUrl);

    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF14162B),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFF30334A),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: cover.isNotEmpty
                ? Image.network(
                    cover,
                    height: 200,
                    width: double.infinity,
                    fit: BoxFit.contain,
                    loadingBuilder: (context, child, progress) {
                      if (progress == null) return child;
                      return const SizedBox(
                        height: 200,
                        width: double.infinity,
                        child: Center(
                          child: CircularProgressIndicator(),
                        ),
                      );
                    },
                    errorBuilder: (_, _, _) {
                      return coverKosong();
                    },
                  )
                : coverKosong(),
          ),

          const SizedBox(height: 16),

          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 6,
            ),
            decoration: BoxDecoration(
              color: warna.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              skripsi.peminatan,
              style: TextStyle(
                color: warna,
                fontSize: 12,
              ),
            ),
          ),

          const SizedBox(height: 12),

          Text(
            skripsi.judul,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 10),

          Text(
            skripsi.namaMahasiswa,
            style: const TextStyle(
              color: Color(0xFFA5A8C5),
            ),
          ),

          Text(
            '${skripsi.programStudi} • ${skripsi.tahun}',
            style: const TextStyle(
              color: Color(0xFFA5A8C5),
            ),
          ),

          const SizedBox(height: 12),

          Text(
            skripsi.abstrak,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFFA5A8C5),
              height: 1.5,
            ),
          ),

          const SizedBox(height: 12),

          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
                onPressed: () {
                Navigator.push(
                    context,
                    MaterialPageRoute(
                    builder: (context) => DetailPage(
                        skripsi: skripsi,
                    ),
                    ),
                );
                },
                icon: const Icon(Icons.arrow_forward),
                label: const Text('Lihat Detail'),
            ),
          ),
        ],
      ),
    );
  }

  Widget coverKosong() {
    return Container(
      height: 200,
      width: double.infinity,
      color: const Color(0xFF20233D),
      child: const Icon(
        Icons.menu_book_outlined,
        size: 70,
        color: Color(0xFFB39AFF),
      ),
    );
  }
}

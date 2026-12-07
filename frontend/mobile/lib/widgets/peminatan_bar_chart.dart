import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/dashboard.dart';
import '../utils/format.dart';

/// Warna seri grafik pemetaan. Dibuat konstan agar legenda, tombol filter,
/// dan batang grafik selalu memakai warna yang sama.
const Color warnaGrafikBi = Color(0xFF8B5CF6);
const Color warnaGrafikSa = Color(0xFF22D3EE);

/// Grafik batang distribusi peminatan per angkatan.
///
/// Mengikuti data `byAngkatan` dari `GET /api/pemetaan`: hanya Business
/// Intelligence dan Smart Agriculture yang divisualisasikan. Kategori
/// "Belum memilih" dan data lama tetap ditampilkan sebagai angka pada ringkasan
/// terpisah, tidak digabungkan ke grafik ini.
class PeminatanBarChart extends StatelessWidget {
  const PeminatanBarChart({
    super.key,
    required this.data,
    this.showBi = true,
    this.showSa = true,
    this.height = 220,
  });

  final List<AngkatanStat> data;
  final bool showBi;
  final bool showSa;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (data.isEmpty) {
      return SizedBox(
        height: height,
        child: const Center(
          child: Text(
            'Belum ada data pemetaan.',
            style: TextStyle(color: Color(0xFFA5A8C5)),
          ),
        ),
      );
    }

    if (!showBi && !showSa) {
      return SizedBox(
        height: height,
        child: const Center(
          child: Text(
            'Pilih minimal satu peminatan untuk ditampilkan.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFFA5A8C5)),
          ),
        ),
      );
    }

    final nilaiMaks = data.fold<int>(0, (maks, baris) {
      final nilai = <int>[
        if (showBi) baris.bi,
        if (showSa) baris.sa,
      ].fold<int>(0, (a, b) => a > b ? a : b);
      return math.max(maks, nilai);
    });

    return LayoutBuilder(
      builder: (context, constraints) {
        final lebarTersedia = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 320.0;
        final jumlah = data.length;
        // Sampai empat angkatan, grafik memenuhi lebar layar. Lebih dari itu
        // grafik dapat digeser horizontal agar label tidak berdesakan.
        final lebarGrup = jumlah <= 4
            ? lebarTersedia / jumlah
            : math.max(64.0, lebarTersedia / 5);
        final lebarIsi = math.max(lebarTersedia, lebarGrup * jumlah);

        return SizedBox(
          height: height,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: lebarIsi,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: data
                    .map(
                      (baris) => _GrupBatang(
                        baris: baris,
                        lebar: lebarGrup,
                        nilaiMaks: nilaiMaks,
                        showBi: showBi,
                        showSa: showSa,
                      ),
                    )
                    .toList(),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _GrupBatang extends StatelessWidget {
  const _GrupBatang({
    required this.baris,
    required this.lebar,
    required this.nilaiMaks,
    required this.showBi,
    required this.showSa,
  });

  final AngkatanStat baris;
  final double lebar;
  final int nilaiMaks;
  final bool showBi;
  final bool showSa;

  @override
  Widget build(BuildContext context) {
    final lebarBatang = (lebar / 4).clamp(8.0, 26.0);

    return Tooltip(
      message:
          'Angkatan ${baris.angkatan}\n'
          'BI: ${formatAngka(baris.bi)}\n'
          'SA: ${formatAngka(baris.sa)}\n'
          'Total: ${formatAngka(baris.totalMahasiswa)} mahasiswa',
      child: SizedBox(
        width: lebar,
        child: Column(
          mainAxisSize: MainAxisSize.max,
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  // Sisakan ruang untuk label nilai di atas setiap batang.
                  final tinggiArea = math.max(0.0, constraints.maxHeight - 18);
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (showBi)
                        _Batang(
                          nilai: baris.bi,
                          tinggiMaks: tinggiArea,
                          nilaiMaks: nilaiMaks,
                          lebar: lebarBatang,
                          warna: warnaGrafikBi,
                        ),
                      if (showBi && showSa) const SizedBox(width: 6),
                      if (showSa)
                        _Batang(
                          nilai: baris.sa,
                          tinggiMaks: tinggiArea,
                          nilaiMaks: nilaiMaks,
                          lebar: lebarBatang,
                          warna: warnaGrafikSa,
                        ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 6),
            Text(
              baris.angkatan,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xFFA5A8C5),
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Batang extends StatelessWidget {
  const _Batang({
    required this.nilai,
    required this.tinggiMaks,
    required this.nilaiMaks,
    required this.lebar,
    required this.warna,
  });

  final int nilai;
  final double tinggiMaks;
  final int nilaiMaks;
  final double lebar;
  final Color warna;

  @override
  Widget build(BuildContext context) {
    final tinggi = nilaiMaks <= 0
        ? 2.0
        : math.max(2.0, tinggiMaks * (nilai / nilaiMaks));

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          formatAngka(nilai),
          style: TextStyle(
            color: warna,
            fontSize: 9,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 3),
        Container(
          width: lebar,
          height: tinggi,
          decoration: BoxDecoration(
            color: warna,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
          ),
        ),
      ],
    );
  }
}

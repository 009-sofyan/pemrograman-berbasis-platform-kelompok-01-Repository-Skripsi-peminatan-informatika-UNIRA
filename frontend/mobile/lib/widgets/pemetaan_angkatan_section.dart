import 'package:flutter/material.dart';

import '../models/dashboard.dart';
import '../utils/format.dart';
import 'dashboard_ui.dart';
import 'peminatan_bar_chart.dart';

/// Bagian grafik pemetaan per angkatan yang dapat dipakai ulang di Beranda
/// maupun halaman Pemetaan.
///
/// Data, perhitungan, filter, dan ringkasan mengikuti halaman Beranda web:
/// grafik memakai `byAngkatan` dari `GET /api/pemetaan`, filter dapat memilih
/// satu angkatan, dan seri BI/SA dapat disembunyikan.
class PemetaanAngkatanSection extends StatefulWidget {
  const PemetaanAngkatanSection({
    super.key,
    required this.data,
    required this.isLoading,
    required this.errorMessage,
    required this.onRetry,
  });

  final PemetaanData? data;
  final bool isLoading;
  final String? errorMessage;
  final Future<void> Function() onRetry;

  @override
  State<PemetaanAngkatanSection> createState() =>
      _PemetaanAngkatanSectionState();
}

class _PemetaanAngkatanSectionState extends State<PemetaanAngkatanSection> {
  String filterAngkatan = '';
  bool showBi = true;
  bool showSa = true;

  List<AngkatanStat> get _daftarAngkatan {
    final daftar = [...(widget.data?.byAngkatan ?? const <AngkatanStat>[])];
    daftar.sort((a, b) {
      final angkaA = int.tryParse(a.angkatan);
      final angkaB = int.tryParse(b.angkatan);
      if (angkaA != null && angkaB != null) {
        return angkaA.compareTo(angkaB);
      }
      return a.angkatan.compareTo(b.angkatan);
    });
    return daftar;
  }

  AngkatanStat? _cariTerpilih(List<AngkatanStat> daftar) {
    for (final baris in daftar) {
      if (baris.angkatan == filterAngkatan) return baris;
    }
    return null;
  }

  String _ringkasan(
    List<AngkatanStat> daftar,
    AngkatanStat? terpilih,
    List<AngkatanStat> dataGrafik,
  ) {
    if (dataGrafik.isEmpty) {
      return 'Belum ada data pemetaan untuk ditampilkan.';
    }

    if (terpilih != null) {
      final pemenang = terpilih.bi >= terpilih.sa ? 'BI' : 'SA';
      final nilaiTerbesar = terpilih.bi >= terpilih.sa
          ? terpilih.bi
          : terpilih.sa;
      return '$pemenang mendominasi angkatan ${terpilih.angkatan} sebesar '
          '${formatPersen(nilaiTerbesar, terpilih.bi + terpilih.sa)}.';
    }

    final totalBi = daftar.fold<int>(0, (total, baris) => total + baris.bi);
    final totalSa = daftar.fold<int>(0, (total, baris) => total + baris.sa);
    if (totalBi + totalSa == 0) {
      return 'Mahasiswa belum memilih peminatan.';
    }

    final pemenang = totalBi >= totalSa
        ? 'Business Intelligence'
        : 'Smart Agriculture';
    final nilaiTerbesar = totalBi >= totalSa ? totalBi : totalSa;
    return '$pemenang mendominasi dengan ${formatAngka(nilaiTerbesar)} '
        'mahasiswa dari ${formatAngka(totalBi + totalSa)} yang sudah memilih.';
  }

  @override
  Widget build(BuildContext context) {
    final daftar = _daftarAngkatan;
    final nilaiFilter = daftar.any((baris) => baris.angkatan == filterAngkatan)
        ? filterAngkatan
        : '';
    final terpilih = nilaiFilter.isEmpty ? null : _cariTerpilih(daftar);
    final dataGrafik = terpilih != null ? [terpilih] : daftar;
    final totalDipilih = dataGrafik.fold<int>(
      0,
      (total, baris) => total + baris.bi + baris.sa,
    );
    final totalMahasiswa = dataGrafik.fold<int>(
      0,
      (total, baris) => total + baris.totalMahasiswa,
    );

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: warnaPrimary.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.bar_chart_rounded,
                  color: warnaAccent,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Distribusi per angkatan',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      terpilih != null
                          ? 'Angkatan ${terpilih.angkatan} · '
                                '${formatAngka(totalMahasiswa)} mahasiswa'
                          : 'Seluruh angkatan · '
                                '${formatAngka(totalDipilih)} mahasiswa sudah memilih',
                      style: const TextStyle(
                        color: warnaMuted,
                        fontSize: 11,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            key: ValueKey('filter-angkatan-$nilaiFilter-${daftar.length}'),
            initialValue: nilaiFilter,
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
              const DropdownMenuItem(value: '', child: Text('Semua angkatan')),
              ...daftar.reversed.map(
                (baris) => DropdownMenuItem(
                  value: baris.angkatan,
                  child: Text('Angkatan ${baris.angkatan}'),
                ),
              ),
            ],
            onChanged: widget.isLoading
                ? null
                : (value) {
                    setState(() => filterAngkatan = value ?? '');
                  },
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _tombolSeri(
                label: 'Business Intelligence',
                aktif: showBi,
                warna: warnaGrafikBi,
                onTap: () => setState(() => showBi = !showBi),
              ),
              _tombolSeri(
                label: 'Smart Agriculture',
                aktif: showSa,
                warna: warnaGrafikSa,
                onTap: () => setState(() => showSa = !showSa),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (widget.isLoading)
            const LoadingState(label: 'Memuat pemetaan peminatan...')
          else if (widget.errorMessage != null)
            _pesanKesalahan(widget.errorMessage!)
          else if (daftar.isEmpty)
            const _PesanKosong()
          else ...[
            PeminatanBarChart(data: dataGrafik, showBi: showBi, showSa: showSa),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: warnaPrimary.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: warnaPrimary.withValues(alpha: 0.28)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.auto_awesome_outlined,
                    size: 16,
                    color: warnaSa,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _ringkasan(daftar, terpilih, dataGrafik),
                      style: const TextStyle(
                        color: Color(0xFFE6E7F5),
                        fontSize: 12,
                        height: 1.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: dataGrafik
                  .map(
                    (baris) => StatusBadge(
                      label:
                          '${baris.angkatan} • ${formatAngka(baris.totalMahasiswa)} mhs',
                      color: warnaMuted,
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => widget.onRetry(),
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Muat ulang'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _tombolSeri({
    required String label,
    required bool aktif,
    required Color warna,
    required VoidCallback onTap,
  }) {
    return FilterChip(
      selected: aktif,
      onSelected: (_) => onTap(),
      showCheckmark: false,
      avatar: Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: aktif ? warna : warnaMuted,
        ),
      ),
      label: Text(label),
      labelStyle: TextStyle(
        color: aktif ? Colors.white : warnaMuted,
        fontSize: 11,
        fontWeight: FontWeight.w600,
      ),
      selectedColor: warna.withValues(alpha: 0.22),
      backgroundColor: const Color(0xFF171A30),
      side: BorderSide(
        color: aktif ? warna.withValues(alpha: 0.55) : warnaBorder,
      ),
    );
  }

  Widget _pesanKesalahan(String pesan) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 22),
      child: Column(
        children: [
          const Icon(Icons.cloud_off_outlined, color: warnaMuted, size: 32),
          const SizedBox(height: 10),
          Text(
            pesan,
            textAlign: TextAlign.center,
            style: const TextStyle(color: warnaMuted, height: 1.5),
          ),
          const SizedBox(height: 6),
          TextButton(
            onPressed: () => widget.onRetry(),
            child: const Text('Coba lagi'),
          ),
        ],
      ),
    );
  }
}

class _PesanKosong extends StatelessWidget {
  const _PesanKosong();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 26),
      child: Column(
        children: [
          Icon(Icons.bar_chart_outlined, color: warnaAccent, size: 36),
          SizedBox(height: 10),
          Text(
            'Belum ada data pemetaan',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          SizedBox(height: 4),
          Text(
            'Distribusi akan tampil setelah data angkatan mahasiswa tersedia.',
            textAlign: TextAlign.center,
            style: TextStyle(color: warnaMuted, fontSize: 12, height: 1.5),
          ),
        ],
      ),
    );
  }
}

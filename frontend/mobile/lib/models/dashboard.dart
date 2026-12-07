import 'parse.dart';

class StatusTotal {
  const StatusTotal({required this.status, required this.total});

  final String status;
  final int total;

  factory StatusTotal.fromJson(Map<String, dynamic> json) => StatusTotal(
        status: jsonString(json['status']),
        total: jsonInt(json['total']),
      );
}

class PeminatanTotal {
  const PeminatanTotal({required this.peminatan, required this.total});

  final String? peminatan;
  final int total;

  factory PeminatanTotal.fromJson(Map<String, dynamic> json) => PeminatanTotal(
        peminatan: jsonNullableString(json['peminatan']),
        total: jsonInt(json['totalMahasiswa'] ?? json['total']),
      );
}

class DashboardData {
  const DashboardData({
    required this.totalMahasiswa,
    required this.totalSkripsi,
    required this.statusSkripsi,
    required this.peminatanMahasiswa,
  });

  final int totalMahasiswa;
  final int totalSkripsi;
  final List<StatusTotal> statusSkripsi;
  final List<PeminatanTotal> peminatanMahasiswa;

  factory DashboardData.fromJson(Map<String, dynamic> json) => DashboardData(
        totalMahasiswa: jsonInt(json['totalMahasiswa']),
        totalSkripsi: jsonInt(json['totalSkripsi']),
        statusSkripsi: jsonMapList(
          json['statusskripsi'] ?? json['statusSkripsi'],
        ).map(StatusTotal.fromJson).toList(),
        peminatanMahasiswa: jsonMapList(json['peminatanMahasiswa'])
            .map(PeminatanTotal.fromJson)
            .toList(),
      );

  int statusTotal(String status) => statusSkripsi
      .where((item) => item.status.toLowerCase() == status)
      .fold(0, (total, item) => total + item.total);

  int get totalDraft => statusTotal('draft');
  int get totalDiajukan => statusTotal('diajukan');
  int get totalDisetujui => statusTotal('disetujui');
  int get totalDitolak => statusTotal('ditolak');

  int peminatanTotal(String? peminatan) => peminatanMahasiswa
      .where((item) => item.peminatan == peminatan)
      .fold(0, (total, item) => total + item.total);

  int get totalBelumMemilih => peminatanTotal(null);
}

class AngkatanStat {
  const AngkatanStat({
    required this.angkatan,
    required this.totalMahasiswa,
    required this.bi,
    required this.sa,
    required this.belumMemilih,
    required this.lainnya,
  });

  final String angkatan;
  final int totalMahasiswa;
  final int bi;
  final int sa;
  final int belumMemilih;
  final int lainnya;

  factory AngkatanStat.fromJson(Map<String, dynamic> json) => AngkatanStat(
        angkatan: jsonString(json['angkatan']),
        totalMahasiswa: jsonInt(json['totalMahasiswa']),
        bi: jsonInt(json['bi']),
        sa: jsonInt(json['sa']),
        belumMemilih: jsonInt(json['belumMemilih']),
        lainnya: jsonInt(json['lainnya']),
      );
}

class PemetaanData {
  const PemetaanData({
    required this.totalMahasiswa,
    required this.totalMemilih,
    required this.data,
    required this.byAngkatan,
  });

  static const businessIntelligence = 'Business Intelligence';
  static const smartAgriculture = 'Smart Agriculture';

  final int totalMahasiswa;
  final int totalMemilih;
  final List<PeminatanTotal> data;
  final List<AngkatanStat> byAngkatan;

  factory PemetaanData.fromJson(Map<String, dynamic> json) => PemetaanData(
        totalMahasiswa: jsonInt(json['totalMahasiswa']),
        totalMemilih: jsonInt(json['totalMemilih']),
        data: jsonMapList(json['data']).map(PeminatanTotal.fromJson).toList(),
        byAngkatan: jsonMapList(json['byAngkatan'])
            .map(AngkatanStat.fromJson)
            .toList(),
      );

  int peminatanTotal(String? peminatan) => data
      .where((item) => item.peminatan == peminatan)
      .fold(0, (total, item) => total + item.total);

  int get totalBi => peminatanTotal(businessIntelligence);
  int get totalSa => peminatanTotal(smartAgriculture);
  int get totalBelumMemilih => peminatanTotal(null);

  /// Peminatan lama/tidak valid, yaitu nilai yang bukan BI, SA, atau null.
  /// Data ini tidak digabungkan ke BI/SA maupun Belum memilih agar laporan
  /// tetap sesuai isi database.
  List<PeminatanTotal> get peminatanLainnya => data
      .where(
        (item) =>
            item.peminatan != null &&
            item.peminatan != businessIntelligence &&
            item.peminatan != smartAgriculture,
      )
      .toList();

  int get totalLainnya =>
      peminatanLainnya.fold(0, (total, item) => total + item.total);

  /// Jumlah mahasiswa yang benar-benar memilih salah satu peminatan resmi.
  int get totalMemilihValid => totalBi + totalSa;
}

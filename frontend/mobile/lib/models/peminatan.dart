import 'parse.dart';

class PeminatanSaya {
  const PeminatanSaya({
    required this.id,
    required this.nim,
    required this.programStudi,
    required this.peminatan,
  });

  final int id;
  final String nim;
  final String programStudi;
  final String? peminatan;

  factory PeminatanSaya.fromJson(Map<String, dynamic> json) => PeminatanSaya(
        id: jsonInt(json['id']),
        nim: jsonString(json['nim']),
        programStudi: jsonString(json['programStudi']),
        peminatan: jsonNullableString(json['peminatan']),
      );

  bool get sudahMemilih => peminatan != null;
  String get label => peminatan ?? 'Belum memilih';
}

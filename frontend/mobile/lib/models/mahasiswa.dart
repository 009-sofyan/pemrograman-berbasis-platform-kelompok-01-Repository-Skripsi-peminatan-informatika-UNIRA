import 'parse.dart';

class MahasiswaData {
  const MahasiswaData({
    required this.id,
    required this.userId,
    required this.nama,
    required this.email,
    required this.nim,
    required this.programStudi,
    required this.peminatan,
  });

  final int id;
  final int userId;
  final String nama;
  final String email;
  final String nim;
  final String programStudi;
  final String? peminatan;

  factory MahasiswaData.fromJson(Map<String, dynamic> json) => MahasiswaData(
        id: jsonInt(json['id']),
        userId: jsonInt(json['userId']),
        nama: jsonString(json['nama']),
        email: jsonString(json['email']),
        nim: jsonString(json['nim']),
        programStudi: jsonString(json['programStudi']),
        peminatan: jsonNullableString(json['peminatan']),
      );

  String get peminatanLabel => peminatan ?? 'Belum memilih';

  String get angkatan {
    final match = RegExp(r'^(20\d{2})').firstMatch(nim.trim());
    if (match != null) return match.group(1)!;
    final short = RegExp(r'^(\d{2})').firstMatch(nim.trim());
    if (short != null) return '20${short.group(1)}';
    return '-';
  }
}

class Skripsi {
  final int id;
  final String judul;
  final String abstrak;
  final int tahun;
  final String status;
  final String programStudi;
  final String peminatan;
  final String namaMahasiswa;
  final String? coverUrl;
  final String? fileUrl;
  final DateTime? createdAt;

  Skripsi({
    required this.id,
    required this.judul,
    required this.abstrak,
    required this.tahun,
    required this.status,
    required this.programStudi,
    required this.peminatan,
    required this.namaMahasiswa,
    this.coverUrl,
    this.fileUrl,
    this.createdAt,
  });

  factory Skripsi.fromJson(Map<String, dynamic> json) {
    return Skripsi(
      id: _asInt(json['id']),
      judul: _asString(json['judul']),
      abstrak: _asString(json['abstrak']),
      tahun: _asInt(json['tahun']),
      status: _asString(json['status']),
      programStudi: _asString(json['programStudi']),
      peminatan: _asString(json['peminatan']),
      namaMahasiswa: _asString(json['namaMahasiswa']),
      coverUrl: _asNullableString(json['coverUrl']),
      fileUrl: _asNullableString(json['fileUrl']),
      createdAt: DateTime.tryParse(_asString(json['createdAt'])),
    );
  }

  static int _asInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  static String _asString(Object? value) => value?.toString() ?? '';

  static String? _asNullableString(Object? value) {
    final text = value?.toString().trim();
    return (text == null || text.isEmpty) ? null : text;
  }
}

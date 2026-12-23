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
    this.simatLinked = false,
    this.statusAkademik,
    this.identitySource = 'local',
    required this.localNama,
    required this.localEmail,
    required this.localNim,
    required this.localProgramStudi,
    this.localAvatarUrl,
    this.avatarUrl,
    this.avatarSource,
    this.simatPhotoUrl,
  });

  final int id;
  final int userId;

  /// Identitas tampilan: snapshot SIMAT terverifikasi bila tersedia,
  /// selain itu data akun lokal.
  final String nama;
  final String email;
  final String nim;
  final String programStudi;
  final String? statusAkademik;
  final String? peminatan;
  final bool simatLinked;

  /// `simat` bila identitas tampilan berasal dari snapshot SIMAT yang sah.
  final String identitySource;

  /// Data akun lokal untuk autentikasi dan formulir edit.
  final String localNama;
  final String localEmail;
  final String localNim;
  final String localProgramStudi;
  final String? localAvatarUrl;

  /// Foto tampilan yang sudah tervalidasi backend (proxy SIMAT atau lokal).
  final String? avatarUrl;
  final String? avatarSource;
  final String? simatPhotoUrl;

  factory MahasiswaData.fromJson(Map<String, dynamic> json) {
    final nama = jsonString(json['nama']);
    final email = jsonString(json['email']);
    final nim = jsonString(json['nim']);
    final programStudi = jsonString(json['programStudi']);

    return MahasiswaData(
      id: jsonInt(json['id']),
      userId: jsonInt(json['userId']),
      nama: nama,
      email: email,
      nim: nim,
      programStudi: programStudi,
      peminatan: jsonNullableString(json['peminatan']),
      simatLinked: jsonBool(json['simatLinked']),
      statusAkademik: jsonNullableString(json['statusAkademik']),
      identitySource: jsonNullableString(json['identitySource']) ?? 'local',
      localNama: jsonNullableString(json['localNama']) ?? nama,
      localEmail: jsonNullableString(json['localEmail']) ?? email,
      localNim: jsonNullableString(json['localNim']) ?? nim,
      localProgramStudi:
          jsonNullableString(json['localProgramStudi']) ?? programStudi,
      localAvatarUrl: jsonNullableString(json['localAvatarUrl']),
      avatarUrl: jsonNullableString(json['avatarUrl']),
      avatarSource: jsonNullableString(json['avatarSource']),
      simatPhotoUrl: jsonNullableString(json['simatPhotoUrl']),
    );
  }

  String get peminatanLabel => peminatan ?? 'Belum memilih';

  bool get hasVerifiedSimatIdentity =>
      simatLinked && identitySource == 'simat';

  String? get fotoUrl {
    final display = avatarUrl;
    if (display != null && display.isNotEmpty) return display;
    if (simatPhotoUrl != null && simatPhotoUrl!.isNotEmpty) {
      return simatPhotoUrl;
    }
    if (localAvatarUrl != null && localAvatarUrl!.isNotEmpty) {
      return localAvatarUrl;
    }
    return null;
  }

  String get angkatan {
    final match = RegExp(r'^(20\d{2})').firstMatch(nim.trim());
    if (match != null) return match.group(1)!;
    final short = RegExp(r'^(\d{2})').firstMatch(nim.trim());
    if (short != null) return '20${short.group(1)}';
    return '-';
  }
}

import 'parse.dart';

class RegistrationItem {
  const RegistrationItem({
    required this.id,
    required this.nama,
    required this.email,
    required this.nimClaim,
    required this.programStudiClaim,
    required this.createdAt,
    required this.status,
    required this.verifiedAt,
    required this.rejectReason,
  });

  final int id;
  final String nama;
  final String email;
  final String? nimClaim;
  final String? programStudiClaim;
  final DateTime? createdAt;
  final String status;
  final DateTime? verifiedAt;
  final String? rejectReason;

  factory RegistrationItem.fromJson(Map<String, dynamic> json) =>
      RegistrationItem(
        id: jsonInt(json['id']),
        nama: jsonString(json['nama']),
        email: jsonString(json['email']),
        nimClaim: jsonNullableString(json['nimClaim']),
        programStudiClaim: jsonNullableString(json['programStudiClaim']),
        createdAt: jsonDate(json['createdAt']),
        status: jsonString(json['status']),
        verifiedAt: jsonDate(json['verifiedAt']),
        rejectReason: jsonNullableString(json['rejectReason']),
      );

  bool get isPending => status == 'PENDING_VERIFICATION';

  String get statusLabel {
    switch (status) {
      case 'ACTIVE':
        return 'Aktif';
      case 'PENDING_VERIFICATION':
        return 'Menunggu verifikasi';
      case 'REJECTED':
        return 'Ditolak';
      default:
        return status.isEmpty ? '-' : status;
    }
  }
}

class RegistrationPage {
  const RegistrationPage({
    required this.items,
    required this.total,
    required this.page,
    required this.limit,
    required this.counts,
  });

  final List<RegistrationItem> items;
  final int total;
  final int page;
  final int limit;
  final Map<String, int> counts;

  factory RegistrationPage.fromJson(Map<String, dynamic> json) {
    final rawCounts = json['counts'];
    final counts = <String, int>{};
    if (rawCounts is Map) {
      rawCounts.forEach((key, value) {
        counts[key.toString()] = jsonInt(value);
      });
    }

    return RegistrationPage(
      items: jsonMapList(json['data'])
          .map(RegistrationItem.fromJson)
          .toList(),
      total: jsonInt(json['total']),
      page: jsonInt(json['page']),
      limit: jsonInt(json['limit']),
      counts: counts,
    );
  }

  int countOf(String status) => counts[status] ?? 0;
}

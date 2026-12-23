import 'parse.dart';

class SimatLinkTarget {
  const SimatLinkTarget({
    required this.id,
    required this.nama,
    required this.email,
    required this.role,
    required this.status,
    required this.claimNim,
    required this.nim,
  });

  final int id;
  final String nama;
  final String email;
  final String role;
  final String status;
  final String? claimNim;
  final String? nim;

  String get roleLabel {
    switch (role) {
      case 'mahasiswa':
        return 'Mahasiswa';
      case 'kaprodi':
        return 'Kaprodi';
      case 'tendik':
        return 'Tendik';
      default:
        return role.isEmpty ? '-' : role;
    }
  }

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

  factory SimatLinkTarget.fromJson(Map<String, dynamic> json) =>
      SimatLinkTarget(
        id: jsonInt(json['id']),
        nama: jsonString(json['nama']),
        email: jsonString(json['email']),
        role: jsonString(json['role']),
        status: jsonString(json['status']),
        claimNim: jsonNullableString(json['claimNim']),
        nim: jsonNullableString(json['nim']),
      );
}

class SimatLinkRequestItem {
  const SimatLinkRequestItem({
    required this.id,
    required this.provider,
    required this.providerUserId,
    required this.simatNama,
    required this.simatEmail,
    required this.simatProgramStudi,
    required this.simatStatusAkademik,
    required this.targetUserId,
    required this.isNewAccount,
    required this.status,
    required this.requestedAt,
    required this.reviewedAt,
    required this.rejectReason,
    required this.target,
  });

  final int id;
  final String provider;
  final String providerUserId;
  final String simatNama;
  final String simatEmail;
  final String simatProgramStudi;
  final String simatStatusAkademik;
  final int? targetUserId;
  final bool isNewAccount;
  final String status;
  final DateTime? requestedAt;
  final DateTime? reviewedAt;
  final String? rejectReason;
  final SimatLinkTarget? target;

  bool get isPending => status == 'PENDING';

  String get statusLabel {
    switch (status) {
      case 'PENDING':
        return 'Menunggu';
      case 'APPROVED':
        return 'Disetujui';
      case 'REJECTED':
        return 'Ditolak';
      default:
        return status.isEmpty ? '-' : status;
    }
  }

  factory SimatLinkRequestItem.fromJson(Map<String, dynamic> json) {
    final rawTarget = json['target'];
    return SimatLinkRequestItem(
      id: jsonInt(json['id']),
      provider: jsonString(json['provider']),
      providerUserId: jsonString(json['providerUserId']),
      simatNama: jsonString(json['simatNama']),
      simatEmail: jsonString(json['simatEmail']),
      simatProgramStudi: jsonString(json['simatProgramStudi']),
      simatStatusAkademik: jsonString(json['simatStatusAkademik']),
      targetUserId:
          json['targetUserId'] == null ? null : jsonInt(json['targetUserId']),
      isNewAccount: json['isNewAccount'] == true,
      status: jsonString(json['status']),
      requestedAt: jsonDate(json['requestedAt']),
      reviewedAt: jsonDate(json['reviewedAt']),
      rejectReason: jsonNullableString(json['rejectReason']),
      target: rawTarget is Map<String, dynamic>
          ? SimatLinkTarget.fromJson(rawTarget)
          : null,
    );
  }
}

class SimatLinkPage {
  const SimatLinkPage({
    required this.items,
    required this.total,
    required this.page,
    required this.limit,
    required this.counts,
  });

  final List<SimatLinkRequestItem> items;
  final int total;
  final int page;
  final int limit;
  final Map<String, int> counts;

  factory SimatLinkPage.fromJson(Map<String, dynamic> json) {
    final rawCounts = json['counts'];
    final counts = <String, int>{};
    if (rawCounts is Map) {
      rawCounts.forEach((key, value) {
        counts[key.toString()] = jsonInt(value);
      });
    }

    return SimatLinkPage(
      items: jsonMapList(json['data'])
          .map(SimatLinkRequestItem.fromJson)
          .toList(),
      total: jsonInt(json['total']),
      page: jsonInt(json['page']),
      limit: jsonInt(json['limit']),
      counts: counts,
    );
  }

  int countOf(String status) => counts[status] ?? 0;
}

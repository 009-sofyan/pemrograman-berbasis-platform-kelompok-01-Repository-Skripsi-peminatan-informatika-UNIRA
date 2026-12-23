import 'parse.dart';
import 'registration.dart';
import 'simat_link.dart';

class VerificationQueuePage {
  const VerificationQueuePage({
    required this.items,
    required this.total,
    required this.page,
    required this.limit,
    required this.counts,
    required this.pendingByCategory,
    required this.kategori,
  });

  final List<VerificationQueueItem> items;
  final int total;
  final int page;
  final int limit;
  final Map<String, int> counts;
  final Map<String, int> pendingByCategory;
  final String kategori;

  factory VerificationQueuePage.fromJson(Map<String, dynamic> json) {
    final counts = <String, int>{};
    final rawCounts = json['counts'];
    if (rawCounts is Map) {
      rawCounts.forEach((key, value) {
        counts[key.toString()] = jsonInt(value);
      });
    }

    final pending = <String, int>{};
    final rawPending = json['pendingByCategory'];
    if (rawPending is Map) {
      rawPending.forEach((key, value) {
        pending[key.toString()] = jsonInt(value);
      });
    }

    return VerificationQueuePage(
      items: jsonMapList(json['data'])
          .map(VerificationQueueItem.fromJson)
          .toList(),
      total: jsonInt(json['total']),
      page: jsonInt(json['page']),
      limit: jsonInt(json['limit']),
      counts: counts,
      pendingByCategory: pending,
      kategori: jsonString(json['kategori']),
    );
  }

  int pendingOf(String kategori) => pendingByCategory[kategori] ?? 0;
  int countOf(String status) => counts[status] ?? 0;
}

class VerificationQueueItem {
  const VerificationQueueItem({
    required this.uid,
    required this.kategori,
    required this.status,
    required this.registration,
    required this.link,
  });

  final String uid;
  final String kategori;
  final String status;
  final RegistrationItem? registration;
  final SimatLinkRequestItem? link;

  bool get isLocal => kategori == 'LOKAL';
  bool get isSimat => kategori == 'SIMAT';
  bool get isPending => status == 'PENDING_VERIFICATION';

  int? get accountId =>
      isLocal ? registration?.id : (link?.target?.id ?? link?.targetUserId);

  String get nama =>
      isLocal ? (registration?.nama ?? '') : (link?.simatNama ?? '');

  String get email =>
      isLocal ? (registration?.email ?? '') : (link?.simatEmail ?? '');

  DateTime? get createdAt =>
      isLocal ? registration?.createdAt : link?.requestedAt;

  String? get rejectReason =>
      isLocal ? registration?.rejectReason : link?.rejectReason;

  String get statusLabel {
    switch (status) {
      case 'ACTIVE':
        return isSimat ? 'Disetujui' : 'Aktif';
      case 'PENDING_VERIFICATION':
        return 'Menunggu';
      case 'REJECTED':
        return 'Ditolak';
      default:
        return status.isEmpty ? '-' : status;
    }
  }

  String get kategoriLabel => isSimat ? 'SIMAT UNIRA' : 'Registrasi Lokal';

  factory VerificationQueueItem.fromJson(Map<String, dynamic> json) {
    final rawRegistration = json['registration'];
    final rawLink = json['link'];
    return VerificationQueueItem(
      uid: jsonString(json['uid']),
      kategori: jsonString(json['kategori']),
      status: jsonString(json['status']),
      registration: rawRegistration is Map<String, dynamic>
          ? RegistrationItem.fromJson(rawRegistration)
          : null,
      link: rawLink is Map<String, dynamic>
          ? SimatLinkRequestItem.fromJson(rawLink)
          : null,
    );
  }
}

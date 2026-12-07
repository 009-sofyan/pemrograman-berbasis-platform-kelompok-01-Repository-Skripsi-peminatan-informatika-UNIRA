const _bulan = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Agu',
  'Sep',
  'Okt',
  'Nov',
  'Des',
];

String formatTanggal(DateTime? tanggal) {
  if (tanggal == null) return '-';
  final lokal = tanggal.toLocal();
  return '${lokal.day} ${_bulan[lokal.month - 1]} ${lokal.year}';
}

String formatTanggalWaktu(DateTime? tanggal) {
  if (tanggal == null) return '-';
  final lokal = tanggal.toLocal();
  final jam = lokal.hour.toString().padLeft(2, '0');
  final menit = lokal.minute.toString().padLeft(2, '0');
  return '${formatTanggal(lokal)} • $jam.$menit';
}

String formatAngka(int nilai) {
  final teks = nilai.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < teks.length; i++) {
    if (i > 0 && (teks.length - i) % 3 == 0) buffer.write('.');
    buffer.write(teks[i]);
  }
  return '${nilai < 0 ? '-' : ''}$buffer';
}

String formatPersen(int bagian, int total) {
  if (total <= 0) return '0%';
  return '${((bagian / total) * 100).round()}%';
}

String formatUkuran(int? byte) {
  if (byte == null || byte <= 0) return '-';
  if (byte < 1024) return '$byte B';
  if (byte < 1024 * 1024) {
    return '${(byte / 1024).toStringAsFixed(1)} KB';
  }
  return '${(byte / (1024 * 1024)).toStringAsFixed(1)} MB';
}

String inisialDari(String nama) {
  final trimmed = nama.trim();
  if (trimmed.isEmpty) return '?';
  return trimmed[0].toUpperCase();
}

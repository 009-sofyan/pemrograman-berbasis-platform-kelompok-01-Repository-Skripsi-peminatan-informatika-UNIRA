/// Pembantu kecil untuk membaca nilai JSON yang bisa datang sebagai
/// angka/teks/null dari server.
int jsonInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

double jsonDouble(Object? value) {
  if (value is double) return value;
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0;
}

String jsonString(Object? value) => value?.toString() ?? '';

String? jsonNullableString(Object? value) {
  final text = value?.toString().trim();
  return (text == null || text.isEmpty) ? null : text;
}

DateTime? jsonDate(Object? value) {
  final text = jsonNullableString(value);
  return text == null ? null : DateTime.tryParse(text);
}

List<Map<String, dynamic>> jsonMapList(Object? value) {
  if (value is! List) return const [];
  return value.whereType<Map<String, dynamic>>().toList();
}

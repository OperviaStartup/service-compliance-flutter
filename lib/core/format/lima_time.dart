/// Formats current operational dates in Lima (UTC-05:00).
String formatLimaDateTime(DateTime instant) {
  final lima = instant.toUtc().subtract(const Duration(hours: 5));
  String twoDigits(int value) => value.toString().padLeft(2, '0');
  return '${twoDigits(lima.day)}/${twoDigits(lima.month)}/${lima.year} '
      '${twoDigits(lima.hour)}:${twoDigits(lima.minute)}';
}

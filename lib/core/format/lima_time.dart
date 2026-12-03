/// Calendar fields for an operational instant in Lima (UTC-05:00).
DateTime limaWallTime(DateTime instant) =>
    instant.toUtc().subtract(const Duration(hours: 5));

String formatCalendarDay(DateTime day) =>
    '${_twoDigits(day.day)}/${_twoDigits(day.month)}/${day.year}';

String formatLimaDateTime(DateTime instant) {
  final lima = limaWallTime(instant);
  return '${formatCalendarDay(lima)} ${_twoDigits(lima.hour)}:${_twoDigits(lima.minute)}';
}

String _twoDigits(int value) => value.toString().padLeft(2, '0');

// Small date/time labels for the message list, without pulling in intl.

const _weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _months = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

/// 24-hour local time, e.g. "09:05".
String formatTime(DateTime time) {
  final t = time.toLocal();
  return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

/// "Today", "Yesterday", "Monday 8 December", or with the year when it isn't this year.
String formatDay(DateTime time, {DateTime? now}) {
  final t = time.toLocal();
  final today = (now ?? DateTime.now()).toLocal();
  if (isSameDay(t, today)) return 'Today';
  if (isSameDay(t, today.subtract(const Duration(days: 1)))) return 'Yesterday';
  final base = '${_weekdays[t.weekday - 1]} ${t.day} ${_months[t.month - 1]}';
  return t.year == today.year ? base : '$base ${t.year}';
}

bool isSameDay(DateTime a, DateTime b) {
  final x = a.toLocal(), y = b.toLocal();
  return x.year == y.year && x.month == y.month && x.day == y.day;
}

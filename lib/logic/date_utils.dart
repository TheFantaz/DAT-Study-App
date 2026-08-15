/// Date helpers for streak/review scheduling. All comparisons are date-only
/// (local timezone), so the streak logic is unaffected by clock times.
library;

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// 'yyyy-MM-dd' key for stable storage and string comparison.
String dateKey(DateTime d) {
  final m = d.month.toString().padLeft(2, '0');
  final day = d.day.toString().padLeft(2, '0');
  return '${d.year}-$m-$day';
}

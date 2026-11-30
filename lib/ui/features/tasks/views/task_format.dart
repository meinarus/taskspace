import 'package:material_ui/material_ui.dart';

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String formatDeadline(BuildContext context, DateTime? dueAt, {DateTime? now}) {
  if (dueAt == null) return 'No deadline';
  final localizations = MaterialLocalizations.of(context);
  final time = localizations.formatTimeOfDay(
    TimeOfDay.fromDateTime(dueAt),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
  if (now != null) {
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    if (_sameDay(dueAt, today)) return 'Today, $time';
    if (_sameDay(dueAt, tomorrow)) return 'Tomorrow, $time';
    if (_sameDay(dueAt, yesterday)) return 'Yesterday, $time';
  }
  final date = localizations.formatMediumDate(dueAt);
  return '$date, $time';
}

String formatDoDate(BuildContext context, DateTime doAt, {DateTime? now}) {
  final localizations = MaterialLocalizations.of(context);
  if (now != null) {
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    if (_sameDay(doAt, today)) return 'Do today';
    if (_sameDay(doAt, tomorrow)) return 'Do tomorrow';
    if (_sameDay(doAt, yesterday)) return 'Do yesterday';
  }
  return 'Do ${localizations.formatShortMonthDay(doAt)}';
}

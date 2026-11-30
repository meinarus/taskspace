import 'package:material_ui/material_ui.dart';

TimeOfDay timeOfDayFromMinutes(int minutes) =>
    TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60);

int minutesFromTimeOfDay(TimeOfDay time) => time.hour * 60 + time.minute;

String formatScheduleTime(BuildContext context, int minutes) {
  final localizations = MaterialLocalizations.of(context);
  return localizations.formatTimeOfDay(
    timeOfDayFromMinutes(minutes),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
}

String formatScheduleTimeRange(
  BuildContext context,
  int startMinutes,
  int endMinutes,
) =>
    '${formatScheduleTime(context, startMinutes)} – ${formatScheduleTime(context, endMinutes)}';

String formatDurationMinutes(int minutes) {
  if (minutes <= 0) return '0 mins';
  final hours = minutes ~/ 60;
  final mins = minutes % 60;
  if (hours == 0) return '$mins ${mins == 1 ? 'min' : 'mins'}';
  if (mins == 0) return '$hours ${hours == 1 ? 'hr' : 'hrs'}';
  return '$hours ${hours == 1 ? 'hr' : 'hrs'} $mins ${mins == 1 ? 'min' : 'mins'}';
}

String formatHoursCompact(int totalMinutes) {
  final hours = totalMinutes / 60.0;
  return '${hours.toStringAsFixed(1)} hrs';
}

String formatReminderChip(int minutesBefore) {
  if (minutesBefore == 0) return 'At time';
  if (minutesBefore % 60 == 0) return '${minutesBefore ~/ 60}h';
  return '${minutesBefore}m';
}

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

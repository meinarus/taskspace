import 'package:material_ui/material_ui.dart';

String formatDeadline(BuildContext context, DateTime? dueAt) {
  if (dueAt == null) return 'No deadline';
  final localizations = MaterialLocalizations.of(context);
  final date = localizations.formatMediumDate(dueAt);
  final time = localizations.formatTimeOfDay(
    TimeOfDay.fromDateTime(dueAt),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
  return '$date, $time';
}

const List<int> taskReminderPresets = [0, 15, 60, 1440];
const List<int> classReminderPresets = [5, 10, 15, 30, 60];

String formatReminderOffset(
  int? minutesBefore, {
  String atZeroLabel = 'At deadline',
}) {
  if (minutesBefore == null) return 'No reminder';
  if (minutesBefore == 0) return atZeroLabel;
  if (minutesBefore % 1440 == 0) {
    final days = minutesBefore ~/ 1440;
    return '$days ${days == 1 ? 'day' : 'days'} before';
  }
  if (minutesBefore % 60 == 0) {
    final hours = minutesBefore ~/ 60;
    return '$hours ${hours == 1 ? 'hour' : 'hours'} before';
  }
  return '$minutesBefore ${minutesBefore == 1 ? 'minute' : 'minutes'} before';
}

String? validateReminderMinutes(int? minutesBefore) {
  if (minutesBefore != null && minutesBefore < 0) {
    return 'Enter a valid reminder time.';
  }
  return null;
}

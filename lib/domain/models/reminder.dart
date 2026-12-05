const int reminderMutedSentinel = -1;
const int defaultTaskReminderMinutes = 1440;
const int defaultClassReminderMinutes = 15;

const List<int> taskEarlyReminderPresets = [15, 60, 1440, 2880, 10080];
const List<int> taskReminderPresets = [0, ...taskEarlyReminderPresets];
const List<int> classReminderPresets = [5, 10, 15, 30, 60];

int? resolveEffectiveReminderMinutes(int? itemValue, int? defaultMinutes) {
  if (itemValue == reminderMutedSentinel) return null;
  return itemValue ?? defaultMinutes;
}

int? resolveEffectiveTaskReminderMinutes(
  int? itemValue,
  int? defaultEarlyMinutes,
) {
  if (itemValue == reminderMutedSentinel) return null;
  if (itemValue != null) return itemValue;
  if (defaultEarlyMinutes == null || defaultEarlyMinutes <= 0) return 0;
  return defaultEarlyMinutes;
}

int? normalizeTaskReminderForDeadline(DateTime? dueAt, int? minutesBefore) {
  if (dueAt == null) {
    return minutesBefore == reminderMutedSentinel
        ? reminderMutedSentinel
        : null;
  }
  return minutesBefore;
}

String formatReminderOffset(
  int? minutesBefore, {
  String atZeroLabel = 'At deadline',
}) {
  if (minutesBefore == reminderMutedSentinel) return 'Off';
  if (minutesBefore == null) return 'No reminder';
  if (minutesBefore == 0) return atZeroLabel;
  if (minutesBefore % 10080 == 0) {
    final weeks = minutesBefore ~/ 10080;
    return '$weeks ${weeks == 1 ? 'week' : 'weeks'} before';
  }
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

String formatTaskReminderSchedule(int minutesBefore) {
  if (minutesBefore == reminderMutedSentinel) return 'Off';
  if (minutesBefore == 0) return 'At deadline only';
  return '${formatReminderOffset(minutesBefore)} + at deadline';
}

String? validateReminderMinutes(int? minutesBefore) {
  if (minutesBefore != null && minutesBefore < reminderMutedSentinel) {
    return 'Enter a valid reminder time.';
  }
  return null;
}

enum Weekday {
  monday(DateTime.monday, 'Monday', 'Mon'),
  tuesday(DateTime.tuesday, 'Tuesday', 'Tue'),
  wednesday(DateTime.wednesday, 'Wednesday', 'Wed'),
  thursday(DateTime.thursday, 'Thursday', 'Thu'),
  friday(DateTime.friday, 'Friday', 'Fri'),
  saturday(DateTime.saturday, 'Saturday', 'Sat'),
  sunday(DateTime.sunday, 'Sunday', 'Sun');

  const Weekday(this.isoDay, this.label, this.shortLabel);

  final int isoDay;
  final String label;
  final String shortLabel;

  static Weekday fromIso(int isoDay) => values.firstWhere(
    (day) => day.isoDay == isoDay,
    orElse: () => throw ArgumentError.value(isoDay, 'isoDay', 'Invalid day'),
  );
}

class ClassScheduleDraft {
  const ClassScheduleDraft({
    required this.subjectId,
    required this.day,
    required this.startMinutes,
    required this.endMinutes,
    this.location = '',
    this.reminderMinutesBefore,
  });

  final int? subjectId;
  final Weekday day;
  final int startMinutes;
  final int endMinutes;
  final String location;
  final int? reminderMinutesBefore;

  static String? validateSubject(int? subjectId) {
    if (subjectId == null) return 'Select a subject.';
    return null;
  }

  static String? validateTimeRange(int startMinutes, int endMinutes) {
    if (startMinutes < 0 ||
        startMinutes >= 1440 ||
        endMinutes <= 0 ||
        endMinutes > 1440) {
      return 'Enter a valid class time.';
    }
    if (endMinutes <= startMinutes) {
      return 'End time must be after start time.';
    }
    return null;
  }
}

class ClassScheduleEntry {
  const ClassScheduleEntry({
    required this.id,
    required this.subjectId,
    required this.subjectName,
    required this.day,
    required this.startMinutes,
    required this.endMinutes,
    required this.location,
    this.reminderMinutesBefore,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final int subjectId;
  final String subjectName;
  final Weekday day;
  final int startMinutes;
  final int endMinutes;
  final String location;
  final int? reminderMinutesBefore;
  final DateTime createdAt;
  final DateTime updatedAt;
}

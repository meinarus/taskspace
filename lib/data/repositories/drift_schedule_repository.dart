import 'package:drift/drift.dart';

import '../../domain/models/class_schedule.dart';
import '../../domain/models/reminder.dart';
import '../database/app_database.dart';
import 'schedule_repository.dart';

class DriftScheduleRepository implements ScheduleRepository {
  DriftScheduleRepository(this._database);

  final AppDatabase _database;

  JoinedSelectStatement<HasResultSet, dynamic> _scheduleQuery() =>
      _database.select(_database.classSchedules).join([
        innerJoin(
          _database.subjects,
          _database.subjects.id.equalsExp(_database.classSchedules.subjectId),
        ),
      ]);

  @override
  Stream<List<ClassScheduleEntry>> watchSchedules() {
    final query = _scheduleQuery()
      ..orderBy([
        OrderingTerm.asc(_database.classSchedules.dayOfWeek),
        OrderingTerm.asc(_database.classSchedules.startMinutes),
        OrderingTerm.asc(_database.classSchedules.endMinutes),
        OrderingTerm.asc(_database.subjects.name),
        OrderingTerm.asc(_database.classSchedules.id),
      ]);
    return query.watch().map((rows) => rows.map(_toEntry).toList());
  }

  @override
  Future<List<ClassScheduleEntry>> listSchedules() async {
    final query = _scheduleQuery()
      ..orderBy([
        OrderingTerm.asc(_database.classSchedules.dayOfWeek),
        OrderingTerm.asc(_database.classSchedules.startMinutes),
        OrderingTerm.asc(_database.classSchedules.endMinutes),
        OrderingTerm.asc(_database.subjects.name),
        OrderingTerm.asc(_database.classSchedules.id),
      ]);
    return (await query.get()).map(_toEntry).toList();
  }

  @override
  Future<ClassScheduleEntry?> getSchedule(int id) async {
    final rows =
        await (_scheduleQuery()..where(_database.classSchedules.id.equals(id)))
            .get();
    if (rows.isEmpty) return null;
    return _toEntry(rows.first);
  }

  @override
  Future<List<int>> createSchedules(List<ClassScheduleDraft> drafts) async {
    if (drafts.isEmpty) {
      throw ArgumentError('Select at least one day.');
    }
    for (final draft in drafts) {
      _validateDraft(draft);
    }
    final now = DateTime.now();
    return _database.transaction(() async {
      final ids = <int>[];
      for (final draft in drafts) {
        final id = await _database
            .into(_database.classSchedules)
            .insert(
              ClassSchedulesCompanion.insert(
                subjectId: draft.subjectId!,
                dayOfWeek: draft.day.isoDay,
                startMinutes: draft.startMinutes,
                endMinutes: draft.endMinutes,
                location: Value(draft.location.trim()),
                reminderMinutesBefore: Value(draft.reminderMinutesBefore),
                createdAt: now,
                updatedAt: now,
              ),
            );
        ids.add(id);
      }
      return List.unmodifiable(ids);
    });
  }

  @override
  Future<void> updateSchedule(int id, ClassScheduleDraft draft) async {
    _validateDraft(draft);
    final changed =
        await (_database.update(
          _database.classSchedules,
        )..where((row) => row.id.equals(id))).write(
          ClassSchedulesCompanion(
            subjectId: Value(draft.subjectId!),
            dayOfWeek: Value(draft.day.isoDay),
            startMinutes: Value(draft.startMinutes),
            endMinutes: Value(draft.endMinutes),
            location: Value(draft.location.trim()),
            reminderMinutesBefore: Value(draft.reminderMinutesBefore),
            updatedAt: Value(DateTime.now()),
          ),
        );
    if (changed == 0) throw StateError('Class schedule no longer exists.');
  }

  @override
  Future<void> deleteSchedule(int id) async {
    final deleted = await (_database.delete(
      _database.classSchedules,
    )..where((row) => row.id.equals(id))).go();
    if (deleted == 0) throw StateError('Class schedule no longer exists.');
  }

  void _validateDraft(ClassScheduleDraft draft) {
    final subjectError = ClassScheduleDraft.validateSubject(draft.subjectId);
    if (subjectError != null) throw ArgumentError(subjectError);
    final timeError = ClassScheduleDraft.validateTimeRange(
      draft.startMinutes,
      draft.endMinutes,
    );
    if (timeError != null) throw ArgumentError(timeError);
    final reminderError = validateReminderMinutes(draft.reminderMinutesBefore);
    if (reminderError != null) throw ArgumentError(reminderError);
  }

  ClassScheduleEntry _toEntry(TypedResult result) {
    final schedule = result.readTable(_database.classSchedules);
    final subject = result.readTable(_database.subjects);
    return ClassScheduleEntry(
      id: schedule.id,
      subjectId: schedule.subjectId,
      subjectName: subject.name,
      day: Weekday.fromIso(schedule.dayOfWeek),
      startMinutes: schedule.startMinutes,
      endMinutes: schedule.endMinutes,
      location: schedule.location,
      reminderMinutesBefore: schedule.reminderMinutesBefore,
      createdAt: schedule.createdAt,
      updatedAt: schedule.updatedAt,
    );
  }
}

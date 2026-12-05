import 'dart:async';

import 'package:taskspace/data/repositories/schedule_repository.dart';
import 'package:taskspace/domain/models/class_schedule.dart';
import 'package:taskspace/domain/models/reminder.dart';
import 'package:taskspace/domain/models/task_organization.dart';

import 'memory_organization_repository.dart';

class MemoryScheduleRepository implements ScheduleRepository {
  MemoryScheduleRepository(this._organization);

  final MemoryOrganizationRepository _organization;
  final records = <int, ClassScheduleEntry>{};
  final _changes = StreamController<List<ClassScheduleEntry>>.broadcast();
  int _nextId = 1;
  bool failWrites = false;

  List<ClassScheduleEntry> get _sorted =>
      records.values.map((entry) {
        final liveName = _organization.catalog.nameOf(
          OrganizationKind.subject,
          entry.subjectId,
        );
        if (liveName == null || liveName == entry.subjectName) return entry;
        return ClassScheduleEntry(
          id: entry.id,
          subjectId: entry.subjectId,
          subjectName: liveName,
          day: entry.day,
          startMinutes: entry.startMinutes,
          endMinutes: entry.endMinutes,
          location: entry.location,
          reminderMinutesBefore: entry.reminderMinutesBefore,
          createdAt: entry.createdAt,
          updatedAt: entry.updatedAt,
        );
      }).toList()..sort((a, b) {
        final day = a.day.isoDay.compareTo(b.day.isoDay);
        if (day != 0) return day;
        final start = a.startMinutes.compareTo(b.startMinutes);
        if (start != 0) return start;
        final end = a.endMinutes.compareTo(b.endMinutes);
        if (end != 0) return end;
        return a.id.compareTo(b.id);
      });

  @override
  Stream<List<ClassScheduleEntry>> watchSchedules() =>
      Stream.multi((controller) {
        controller.add(_sorted);
        final subscription = _changes.stream.listen(controller.add);
        controller.onCancel = subscription.cancel;
      });

  @override
  Future<List<ClassScheduleEntry>> listSchedules() async => _sorted;

  @override
  Future<ClassScheduleEntry?> getSchedule(int id) async => records[id];

  @override
  Future<List<int>> createSchedules(List<ClassScheduleDraft> drafts) async {
    _checkWrite();
    if (drafts.isEmpty) throw ArgumentError('Select at least one day.');
    final now = DateTime.now();
    final ids = <int>[];
    for (final draft in drafts) {
      _validate(draft);
      final id = _nextId++;
      records[id] = _entry(id, draft, now, now);
      ids.add(id);
    }
    _changes.add(_sorted);
    return ids;
  }

  @override
  Future<void> updateSchedule(int id, ClassScheduleDraft draft) async {
    _checkWrite();
    _validate(draft);
    final previous = records[id];
    if (previous == null) throw StateError('Class schedule no longer exists.');
    records[id] = _entry(id, draft, previous.createdAt, DateTime.now());
    _changes.add(_sorted);
  }

  @override
  Future<void> deleteSchedule(int id) async {
    _checkWrite();
    if (records.remove(id) == null) {
      throw StateError('Class schedule no longer exists.');
    }
    _changes.add(_sorted);
  }

  void _checkWrite() {
    if (failWrites) throw StateError('Storage unavailable');
  }

  void _validate(ClassScheduleDraft draft) {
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

  ClassScheduleEntry _entry(
    int id,
    ClassScheduleDraft draft,
    DateTime createdAt,
    DateTime updatedAt,
  ) {
    final subjectName =
        _organization.catalog.nameOf(
          OrganizationKind.subject,
          draft.subjectId,
        ) ??
        '';
    return ClassScheduleEntry(
      id: id,
      subjectId: draft.subjectId!,
      subjectName: subjectName,
      day: draft.day,
      startMinutes: draft.startMinutes,
      endMinutes: draft.endMinutes,
      location: draft.location.trim(),
      reminderMinutesBefore: draft.reminderMinutesBefore,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  void replaceAll(List<ClassScheduleEntry> items) {
    records.clear();
    var maxId = 0;
    for (final entry in items) {
      records[entry.id] = entry;
      if (entry.id > maxId) maxId = entry.id;
    }
    if (maxId >= _nextId) _nextId = maxId + 1;
    _changes.add(_sorted);
  }

  Future<void> close() => _changes.close();
}

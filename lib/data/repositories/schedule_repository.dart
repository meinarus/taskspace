import '../../domain/models/class_schedule.dart';

abstract class ScheduleRepository {
  Stream<List<ClassScheduleEntry>> watchSchedules();
  Future<List<ClassScheduleEntry>> listSchedules();
  Future<ClassScheduleEntry?> getSchedule(int id);
  Future<List<int>> createSchedules(List<ClassScheduleDraft> drafts);
  Future<void> updateSchedule(int id, ClassScheduleDraft draft);
  Future<void> deleteSchedule(int id);
}

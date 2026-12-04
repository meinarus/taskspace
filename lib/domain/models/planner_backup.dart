import 'dart:convert';

import 'brightspace_coursework.dart';
import 'class_schedule.dart';
import 'planner_task.dart';
import 'reminder.dart';
import 'task_organization.dart';

class PlannerBackupException implements Exception {
  const PlannerBackupException(this.message);

  final String message;

  @override
  String toString() => message;
}

enum BackupRestoreMode { replace, merge }

class BackupTaskRecord {
  const BackupTaskRecord({
    required this.id,
    required this.title,
    required this.notes,
    required this.dueAt,
    this.doAt,
    required this.priority,
    required this.isCompleted,
    required this.createdAt,
    required this.updatedAt,
    required this.completedAt,
    required this.subjectId,
    required this.folderId,
    required this.labelIds,
    required this.reminderMinutesBefore,
    this.repeat,
    this.repeatDay,
    this.brightspaceOrigin,
    this.brightspaceCourseId,
    this.brightspaceItemKind,
    this.brightspaceItemId,
    this.brightspaceSyncedAt,
    this.brightspaceSourceNotes,
  });

  final int id;
  final String title;
  final String notes;
  final DateTime? dueAt;
  final DateTime? doAt;
  final TaskPriority priority;
  final bool isCompleted;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? completedAt;
  final int? subjectId;
  final int? folderId;
  final List<int> labelIds;
  final int? reminderMinutesBefore;
  final TaskRepeat? repeat;
  final int? repeatDay;
  final String? brightspaceOrigin;
  final String? brightspaceCourseId;
  final BrightspaceItemKind? brightspaceItemKind;
  final String? brightspaceItemId;
  final DateTime? brightspaceSyncedAt;
  final String? brightspaceSourceNotes;

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'notes': notes,
    'dueAt': dueAt?.toUtc().toIso8601String(),
    if (doAt != null) 'doAt': doAt?.toUtc().toIso8601String(),
    'priority': priority.name,
    'isCompleted': isCompleted,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'completedAt': completedAt?.toUtc().toIso8601String(),
    'subjectId': subjectId,
    'folderId': folderId,
    'labelIds': labelIds,
    'reminderMinutesBefore': reminderMinutesBefore,
    'repeat': repeat?.name,
    'repeatDay': repeatDay,
    'brightspaceOrigin': brightspaceOrigin,
    'brightspaceCourseId': brightspaceCourseId,
    'brightspaceItemKind': brightspaceItemKind?.name,
    'brightspaceItemId': brightspaceItemId,
    'brightspaceSyncedAt': brightspaceSyncedAt?.toUtc().toIso8601String(),
    if (brightspaceSourceNotes != null)
      'brightspaceSourceNotes': brightspaceSourceNotes,
  };
}

class BackupScheduleRecord {
  const BackupScheduleRecord({
    required this.id,
    required this.subjectId,
    required this.dayOfWeek,
    required this.startMinutes,
    required this.endMinutes,
    required this.location,
    required this.reminderMinutesBefore,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final int subjectId;
  final int dayOfWeek;
  final int startMinutes;
  final int endMinutes;
  final String location;
  final int? reminderMinutesBefore;
  final DateTime createdAt;
  final DateTime updatedAt;

  Map<String, Object?> toJson() => {
    'id': id,
    'subjectId': subjectId,
    'dayOfWeek': dayOfWeek,
    'startMinutes': startMinutes,
    'endMinutes': endMinutes,
    'location': location,
    'reminderMinutesBefore': reminderMinutesBefore,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };
}

class BackupRestoreResult {
  const BackupRestoreResult({
    required this.taskCount,
    required this.scheduleCount,
    required this.groupCount,
    this.preRestoreEpoch,
    this.liveFolderNames = const {},
    this.newReplaceEpoch,
  });

  final int taskCount;
  final int scheduleCount;
  final int groupCount;
  final int? preRestoreEpoch;
  final Map<int, String> liveFolderNames;
  final int? newReplaceEpoch;
}

class PlannerBackup {
  PlannerBackup({
    required this.exportedAt,
    required List<OrganizationItem> subjects,
    required List<OrganizationItem> folders,
    required List<OrganizationItem> labels,
    required List<BackupTaskRecord> tasks,
    required List<BackupScheduleRecord> schedules,
  }) : subjects = List.unmodifiable(subjects),
       folders = List.unmodifiable(folders),
       labels = List.unmodifiable(labels),
       tasks = List.unmodifiable(tasks),
       schedules = List.unmodifiable(schedules);

  static const formatId = 'taskspace.backup';
  static const currentVersion = 3;

  final DateTime exportedAt;
  final List<OrganizationItem> subjects;
  final List<OrganizationItem> folders;
  final List<OrganizationItem> labels;
  final List<BackupTaskRecord> tasks;
  final List<BackupScheduleRecord> schedules;

  int get groupCount => subjects.length + folders.length + labels.length;

  OrganizationCatalog toOrganizationCatalog() =>
      OrganizationCatalog([...subjects, ...folders, ...labels]);

  List<PlannerTask> toPlannerTasks() => [
    for (final task in tasks)
      PlannerTask(
        id: task.id,
        title: task.title,
        notes: task.notes,
        dueAt: task.dueAt,
        doAt: task.doAt,
        priority: task.priority,
        isCompleted: task.isCompleted,
        createdAt: task.createdAt,
        updatedAt: task.updatedAt,
        completedAt: task.completedAt,
        subjectId: task.subjectId,
        folderId: task.folderId,
        labelIds: task.labelIds,
        reminderMinutesBefore: task.reminderMinutesBefore,
        repeat: task.repeat,
        repeatDay: task.repeatDay,
        brightspaceOrigin: task.brightspaceOrigin,
        brightspaceCourseId: task.brightspaceCourseId,
        brightspaceItemKind: task.brightspaceItemKind,
        brightspaceItemId: task.brightspaceItemId,
        brightspaceSyncedAt: task.brightspaceSyncedAt,
      ),
  ];

  List<ClassScheduleEntry> toClassScheduleEntries() {
    final subjectNames = {for (final item in subjects) item.id: item.name};
    return [
      for (final entry in schedules)
        ClassScheduleEntry(
          id: entry.id,
          subjectId: entry.subjectId,
          subjectName: subjectNames[entry.subjectId] ?? '',
          day: Weekday.fromIso(entry.dayOfWeek),
          startMinutes: entry.startMinutes,
          endMinutes: entry.endMinutes,
          location: entry.location,
          reminderMinutesBefore: entry.reminderMinutesBefore,
          createdAt: entry.createdAt,
          updatedAt: entry.updatedAt,
        ),
    ];
  }

  String suggestedFileName() {
    final local = exportedAt.toLocal();
    final year = local.year.toString().padLeft(4, '0');
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    return 'taskspace-backup-$year-$month-$day.json';
  }

  Map<String, Object?> toJson() => {
    'format': formatId,
    'version': currentVersion,
    'exportedAt': exportedAt.toUtc().toIso8601String(),
    'subjects': [
      for (final item in subjects) {'id': item.id, 'name': item.name},
    ],
    'folders': [
      for (final item in folders) {'id': item.id, 'name': item.name},
    ],
    'labels': [
      for (final item in labels) {'id': item.id, 'name': item.name},
    ],
    'tasks': [for (final task in tasks) task.toJson()],
    'schedules': [for (final entry in schedules) entry.toJson()],
  };

  String toJsonString() => const JsonEncoder.withIndent('  ').convert(toJson());

  static PlannerBackup parseJson(String raw) {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      throw const PlannerBackupException(
        'Selected file is not valid JSON backup data.',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw const PlannerBackupException('Invalid Taskspace backup format.');
    }
    if (decoded['format'] != formatId) {
      throw const PlannerBackupException(
        'This file is not a valid Taskspace backup.',
      );
    }
    final version = decoded['version'];
    if (version is! int || version < 1 || version > currentVersion) {
      throw const PlannerBackupException(
        'This Taskspace backup version is not supported.',
      );
    }
    final exportedAt = _requireDate(decoded['exportedAt'], 'exportedAt');

    final subjects = _parseGroups(
      decoded['subjects'],
      OrganizationKind.subject,
    );
    final folders = _parseGroups(decoded['folders'], OrganizationKind.folder);
    final labels = _parseGroups(decoded['labels'], OrganizationKind.label);

    final subjectIds = {for (final item in subjects) item.id};
    final folderIds = {for (final item in folders) item.id};
    final labelIds = {for (final item in labels) item.id};

    final tasks = _parseTasks(
      decoded['tasks'],
      version: version,
      subjectIds: subjectIds,
      folderIds: folderIds,
      validLabelIds: labelIds,
    );
    final schedules = _parseSchedules(
      decoded['schedules'],
      version: version,
      subjectIds: subjectIds,
    );

    return PlannerBackup(
      exportedAt: exportedAt,
      subjects: subjects,
      folders: folders,
      labels: labels,
      tasks: tasks,
      schedules: schedules,
    );
  }

  static List<OrganizationItem> _parseGroups(
    Object? raw,
    OrganizationKind kind,
  ) {
    if (raw is! List) {
      throw PlannerBackupException(
        'Invalid ${kind.heading.toLowerCase()} list.',
      );
    }
    final seenIds = <int>{};
    final seenNames = <String>{};
    final items = <OrganizationItem>[];
    for (final entry in raw) {
      if (entry is! Map<String, dynamic>) {
        throw const PlannerBackupException('Invalid group entry in backup.');
      }
      final id = _requirePositiveInt(entry['id'], 'group id');
      final name = entry['name'];
      if (name is! String || name.trim().isEmpty) {
        throw const PlannerBackupException(
          'Backup contains an empty group name.',
        );
      }
      final trimmed = name.trim();
      if (!seenIds.add(id)) {
        throw const PlannerBackupException(
          'Backup contains duplicate group IDs.',
        );
      }
      if (!seenNames.add(trimmed.toLowerCase())) {
        throw const PlannerBackupException(
          'Backup contains duplicate group names.',
        );
      }
      items.add(OrganizationItem(id: id, name: trimmed, kind: kind));
    }
    return items;
  }

  static List<BackupTaskRecord> _parseTasks(
    Object? raw, {
    required int version,
    required Set<int> subjectIds,
    required Set<int> folderIds,
    required Set<int> validLabelIds,
  }) {
    if (raw is! List) {
      throw const PlannerBackupException('Invalid tasks list in backup.');
    }
    final seenIds = <int>{};
    final seenBrightspace = <(String, String, BrightspaceItemKind, String)>{};
    final tasks = <BackupTaskRecord>[];
    for (final entry in raw) {
      if (entry is! Map<String, dynamic>) {
        throw const PlannerBackupException('Invalid task entry in backup.');
      }
      final id = _requirePositiveInt(entry['id'], 'task id');
      if (!seenIds.add(id)) {
        throw const PlannerBackupException(
          'Backup contains duplicate task IDs.',
        );
      }
      final title = entry['title'];
      if (title is! String || title.trim().isEmpty) {
        throw const PlannerBackupException(
          'Backup contains a task without a title.',
        );
      }
      final notes = _optionalString(entry['notes']) ?? '';
      final dueAt = _optionalDate(entry['dueAt'], 'dueAt');
      final doAt = _optionalDate(entry['doAt'], 'doAt');
      final priorityName = entry['priority'];
      final priority = TaskPriority.values
          .where((value) => value.name == priorityName)
          .firstOrNull;
      if (priority == null) {
        throw const PlannerBackupException(
          'Backup contains an invalid priority.',
        );
      }
      final isCompleted = entry['isCompleted'];
      if (isCompleted is! bool) {
        throw const PlannerBackupException(
          'Backup contains an invalid completion status.',
        );
      }
      final createdAt = _requireDate(entry['createdAt'], 'createdAt');
      final updatedAt = _requireDate(entry['updatedAt'], 'updatedAt');
      final completedAt = _optionalDate(entry['completedAt'], 'completedAt');

      final subjectId = _optionalInt(entry['subjectId'], 'subjectId');
      if (subjectId != null && !subjectIds.contains(subjectId)) {
        throw const PlannerBackupException(
          'Backup references an unknown subject.',
        );
      }
      final folderId = _optionalInt(entry['folderId'], 'folderId');
      if (folderId != null && !folderIds.contains(folderId)) {
        throw const PlannerBackupException(
          'Backup references an unknown folder.',
        );
      }
      final rawLabels = entry['labelIds'] ?? const <Object?>[];
      if (rawLabels is! List) {
        throw const PlannerBackupException(
          'Backup contains invalid task labels.',
        );
      }
      final labelIds = <int>[];
      final seenTaskLabels = <int>{};
      for (final rawLabelId in rawLabels) {
        if (rawLabelId is! int || !validLabelIds.contains(rawLabelId)) {
          throw const PlannerBackupException(
            'Backup references an unknown label.',
          );
        }
        if (seenTaskLabels.add(rawLabelId)) {
          labelIds.add(rawLabelId);
        }
      }

      final reminderMinutesBefore = _optionalInt(
        entry['reminderMinutesBefore'],
        'reminderMinutesBefore',
      );
      if (validateReminderMinutes(reminderMinutesBefore) != null) {
        throw const PlannerBackupException(
          'Backup contains an invalid task reminder offset.',
        );
      }

      final origin = _optionalString(entry['brightspaceOrigin']);
      final courseId = _optionalString(entry['brightspaceCourseId']);
      final kindRaw = entry['brightspaceItemKind'];
      BrightspaceItemKind? itemKind;
      if (kindRaw != null) {
        itemKind = BrightspaceItemKind.values
            .where((value) => value.name == kindRaw)
            .firstOrNull;
        if (itemKind == null) {
          throw const PlannerBackupException(
            'Backup contains an invalid coursework kind.',
          );
        }
      }
      final itemId = _optionalString(entry['brightspaceItemId']);
      final syncedAt = _optionalDate(
        entry['brightspaceSyncedAt'],
        'brightspaceSyncedAt',
      );
      final sourceNotes = entry['brightspaceSourceNotes'];
      if (sourceNotes != null && sourceNotes is! String) {
        throw const PlannerBackupException(
          'Backup contains invalid Brightspace source notes.',
        );
      }
      final hasAnyBs =
          origin != null ||
          courseId != null ||
          itemKind != null ||
          itemId != null;
      final hasAllBs =
          origin != null &&
          courseId != null &&
          itemKind != null &&
          itemId != null;
      if (hasAnyBs && !hasAllBs) {
        throw const PlannerBackupException(
          'Backup contains incomplete Brightspace task metadata.',
        );
      }
      if (hasAllBs &&
          !seenBrightspace.add((origin, courseId, itemKind, itemId))) {
        throw const PlannerBackupException(
          'Backup contains duplicate Brightspace task keys.',
        );
      }

      final repeatName = version == 1 ? null : entry['repeat'];
      final repeat = TaskRepeat.values
          .where((value) => value.name == repeatName)
          .firstOrNull;
      final repeatDay = version == 1
          ? null
          : _optionalInt(entry['repeatDay'], 'repeatDay');
      if ((repeatName != null &&
              (repeat == null || dueAt == null || isCompleted || hasAnyBs)) ||
          (repeat == TaskRepeat.monthly
              ? repeatDay == null || repeatDay < 1 || repeatDay > 31
              : repeatDay != null)) {
        throw const PlannerBackupException(
          'Backup contains an invalid task repeat schedule.',
        );
      }

      final normalizedTaskReminder = version <= 2
          ? (dueAt == null
                ? null
                : (reminderMinutesBefore ?? reminderMutedSentinel))
          : normalizeTaskReminderForDeadline(dueAt, reminderMinutesBefore);

      tasks.add(
        BackupTaskRecord(
          id: id,
          title: title.trim(),
          notes: notes,
          dueAt: dueAt,
          doAt: doAt,
          priority: priority,
          isCompleted: isCompleted,
          createdAt: createdAt,
          updatedAt: updatedAt,
          completedAt: completedAt,
          subjectId: subjectId,
          folderId: folderId,
          labelIds: List.unmodifiable(labelIds),
          reminderMinutesBefore: normalizedTaskReminder,
          repeat: repeat,
          repeatDay: repeatDay,
          brightspaceOrigin: origin,
          brightspaceCourseId: courseId,
          brightspaceItemKind: itemKind,
          brightspaceItemId: itemId,
          brightspaceSyncedAt: syncedAt,
          brightspaceSourceNotes: hasAllBs ? sourceNotes as String? : null,
        ),
      );
    }
    return tasks;
  }

  static List<BackupScheduleRecord> _parseSchedules(
    Object? raw, {
    required int version,
    required Set<int> subjectIds,
  }) {
    if (raw is! List) {
      throw const PlannerBackupException('Invalid schedules list in backup.');
    }
    final seenIds = <int>{};
    final entries = <BackupScheduleRecord>[];
    for (final entry in raw) {
      if (entry is! Map<String, dynamic>) {
        throw const PlannerBackupException('Invalid schedule entry in backup.');
      }
      final id = _requirePositiveInt(entry['id'], 'schedule id');
      if (!seenIds.add(id)) {
        throw const PlannerBackupException(
          'Backup contains duplicate schedule IDs.',
        );
      }
      final subjectId = _requirePositiveInt(entry['subjectId'], 'subjectId');
      if (!subjectIds.contains(subjectId)) {
        throw const PlannerBackupException(
          'Schedule in backup references an unknown subject.',
        );
      }
      final dayOfWeek = entry['dayOfWeek'];
      if (dayOfWeek is! int || dayOfWeek < 1 || dayOfWeek > 7) {
        throw const PlannerBackupException(
          'Backup contains an invalid weekday.',
        );
      }
      final startMinutes = entry['startMinutes'];
      final endMinutes = entry['endMinutes'];
      if (startMinutes is! int ||
          endMinutes is! int ||
          startMinutes < 0 ||
          endMinutes > 1440 ||
          endMinutes <= startMinutes) {
        throw const PlannerBackupException(
          'Backup contains an invalid class time range.',
        );
      }
      final location = _optionalString(entry['location']) ?? '';
      final reminderMinutesBefore = _optionalInt(
        entry['reminderMinutesBefore'],
        'reminderMinutesBefore',
      );
      if (validateReminderMinutes(reminderMinutesBefore) != null) {
        throw const PlannerBackupException(
          'Backup contains an invalid schedule reminder offset.',
        );
      }
      final normalizedScheduleReminder = version <= 2
          ? (reminderMinutesBefore ?? reminderMutedSentinel)
          : reminderMinutesBefore;
      final createdAt = _requireDate(entry['createdAt'], 'createdAt');
      final updatedAt = _requireDate(entry['updatedAt'], 'updatedAt');

      entries.add(
        BackupScheduleRecord(
          id: id,
          subjectId: subjectId,
          dayOfWeek: dayOfWeek,
          startMinutes: startMinutes,
          endMinutes: endMinutes,
          location: location,
          reminderMinutesBefore: normalizedScheduleReminder,
          createdAt: createdAt,
          updatedAt: updatedAt,
        ),
      );
    }
    return entries;
  }

  static int _requirePositiveInt(Object? raw, String field) {
    if (raw is! int || raw < 1) {
      throw PlannerBackupException('Backup has an invalid $field.');
    }
    return raw;
  }

  static int? _optionalInt(Object? raw, String field) {
    if (raw == null) return null;
    if (raw is! int) {
      throw PlannerBackupException('Backup has an invalid $field.');
    }
    return raw;
  }

  static String? _optionalString(Object? raw) {
    if (raw == null) return null;
    if (raw is! String) {
      throw const PlannerBackupException('Backup contains a non-text field.');
    }
    return raw;
  }

  static DateTime _requireDate(Object? raw, String field) {
    if (raw is! String) {
      throw PlannerBackupException('Backup is missing a valid $field.');
    }
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) {
      throw PlannerBackupException('Backup has an invalid date in $field.');
    }
    return parsed.toLocal();
  }

  static DateTime? _optionalDate(Object? raw, String field) {
    if (raw == null) return null;
    return _requireDate(raw, field);
  }
}

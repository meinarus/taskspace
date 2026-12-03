import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:workmanager/workmanager.dart';

import 'brightspace_background_sync.dart';

abstract class BrightspaceSyncScheduler {
  Future<void> configure({required bool enabled, required bool hasCourses});
  Future<void> cancel();
}

class WorkmanagerBrightspaceSyncScheduler implements BrightspaceSyncScheduler {
  static const uniqueName = 'taskspace.brightspace.coursework_sync';
  static const taskName = 'brightspaceCourseworkSync';
  static const syncFrequency = Duration(hours: 6);

  static bool get isSupportedPlatform => !kIsWeb && Platform.isAndroid;

  static Future<void> initialize() async {
    if (!isSupportedPlatform) return;
    try {
      await Workmanager().initialize(brightspaceWorkmanagerDispatcher);
    } on MissingPluginException {
      // Headless tests and unsupported hosts do not register Workmanager.
    } on PlatformException {
      // Do not block app startup if WorkManager fails to initialize.
    }
  }

  @override
  Future<void> configure({
    required bool enabled,
    required bool hasCourses,
  }) async {
    if (!isSupportedPlatform) return;
    if (!enabled || !hasCourses) {
      await cancel();
      return;
    }
    try {
      await Workmanager().registerPeriodicTask(
        uniqueName,
        taskName,
        frequency: syncFrequency,
        initialDelay: syncFrequency,
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
        constraints: Constraints(networkType: NetworkType.connected),
      );
    } on MissingPluginException {
      // Ignore when running outside a full Android embedding.
    } on PlatformException {
      // Do not block foreground sync if WorkManager cannot schedule.
    }
  }

  @override
  Future<void> cancel() async {
    if (!isSupportedPlatform) return;
    try {
      await Workmanager().cancelByUniqueName(uniqueName);
    } on MissingPluginException {
      // Ignore when running outside a full Android embedding.
    } on PlatformException {
      // Ignore transient scheduler errors.
    }
  }
}

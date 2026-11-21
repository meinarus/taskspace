import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../view_models/schedule_providers.dart';
import 'class_schedule_form_screen.dart';

class ClassScheduleEditScreen extends ConsumerWidget {
  const ClassScheduleEditScreen({required this.scheduleId, super.key});

  final int scheduleId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(scheduleProvider(scheduleId))
        .when(
          data: (schedule) => schedule == null
              ? Scaffold(
                  appBar: AppBar(title: const Text('Edit class')),
                  body: const Center(child: Text('Class schedule not found.')),
                )
              : ClassScheduleFormScreen(schedule: schedule),
          loading: () => Scaffold(
            appBar: AppBar(title: const Text('Edit class')),
            body: const Center(child: CircularProgressIndicator()),
          ),
          error: (error, stackTrace) => Scaffold(
            appBar: AppBar(title: const Text('Edit class')),
            body: Center(
              child: TextButton(
                onPressed: () => ref.invalidate(scheduleProvider(scheduleId)),
                child: const Text(
                  'Could not load the class schedule. Try again',
                ),
              ),
            ),
          ),
        );
  }
}

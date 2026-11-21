import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../ui/features/tasks/views/task_detail_screen.dart';
import '../ui/features/tasks/views/task_edit_screen.dart';
import '../ui/features/tasks/views/task_form_screen.dart';
import '../ui/features/tasks/views/task_list_screen.dart';
import '../ui/features/organization/views/organization_screen.dart';
import '../ui/features/organization/views/organization_tasks_screen.dart';
import '../domain/models/task_organization.dart';
import '../ui/features/brightspace/views/brightspace_screen.dart';
import '../ui/features/brightspace/views/brightspace_login_screen.dart';
import '../ui/features/brightspace/views/brightspace_courses_screen.dart';
import '../ui/features/schedule/views/class_schedule_edit_screen.dart';
import '../ui/features/schedule/views/class_schedule_form_screen.dart';
import '../ui/features/schedule/views/schedule_screen.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        name: 'tasks',
        builder: (context, state) => const TaskListScreen(),
        routes: [
          GoRoute(
            path: 'brightspace',
            builder: (context, state) => const BrightspaceScreen(),
            routes: [
              GoRoute(
                path: 'login',
                builder: (context, state) => BrightspaceLoginScreen(
                  origin: state.extra is String ? state.extra as String : '',
                ),
              ),
              GoRoute(
                path: 'courses',
                builder: (context, state) => const BrightspaceCoursesScreen(),
              ),
            ],
          ),
          GoRoute(
            path: 'organization',
            builder: (context, state) => const OrganizationScreen(),
            routes: [
              GoRoute(
                path: ':kind/:id',
                builder: (context, state) => OrganizationTasksScreen(
                  kind: OrganizationKind.values
                      .where(
                        (kind) => kind.name == state.pathParameters['kind'],
                      )
                      .firstOrNull,
                  groupId: int.tryParse(state.pathParameters['id'] ?? '') ?? -1,
                ),
              ),
            ],
          ),
          GoRoute(
            path: 'schedule',
            builder: (context, state) => const ScheduleScreen(),
            routes: [
              GoRoute(
                path: 'new',
                builder: (context, state) => const ClassScheduleFormScreen(),
              ),
              GoRoute(
                path: ':id/edit',
                builder: (context, state) => ClassScheduleEditScreen(
                  scheduleId:
                      int.tryParse(state.pathParameters['id'] ?? '') ?? -1,
                ),
              ),
            ],
          ),
          GoRoute(
            path: 'tasks/new',
            builder: (context, state) => TaskFormScreen(
              initialGroup: state.extra is OrganizationItem
                  ? state.extra as OrganizationItem
                  : null,
            ),
          ),
          GoRoute(
            path: 'tasks/:id',
            builder: (context, state) => TaskDetailScreen(
              taskId: int.tryParse(state.pathParameters['id'] ?? '') ?? -1,
            ),
            routes: [
              GoRoute(
                path: 'edit',
                builder: (context, state) => TaskEditScreen(
                  taskId: int.tryParse(state.pathParameters['id'] ?? '') ?? -1,
                ),
              ),
            ],
          ),
        ],
      ),
    ],
  );

  ref.onDispose(router.dispose);
  return router;
});

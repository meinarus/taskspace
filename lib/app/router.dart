import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../domain/models/task_organization.dart';
import '../ui/features/backup/views/backup_screen.dart';
import '../ui/features/brightspace/views/brightspace_courses_screen.dart';
import '../ui/features/brightspace/views/brightspace_login_screen.dart';
import '../ui/features/brightspace/views/brightspace_screen.dart';
import '../ui/features/home/views/home_screen.dart';
import '../ui/features/organization/views/organization_screen.dart';
import '../ui/features/organization/views/organization_tasks_screen.dart';
import '../ui/features/schedule/views/class_schedule_edit_screen.dart';
import '../ui/features/schedule/views/class_schedule_form_screen.dart';
import '../ui/features/schedule/views/schedule_screen.dart';
import '../ui/features/settings/views/settings_screen.dart';
import '../ui/features/tasks/views/task_detail_screen.dart';
import '../ui/features/tasks/views/task_edit_screen.dart';
import '../ui/features/tasks/views/task_form_screen.dart';
import '../ui/features/tasks/views/task_list_screen.dart';
import 'app_shell.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final rootNavigatorKey = GlobalKey<NavigatorState>();
  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            AppShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/',
                name: 'home',
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/tasks',
                name: 'tasks',
                builder: (context, state) => const TaskListScreen(),
                routes: [
                  GoRoute(
                    path: 'new',
                    parentNavigatorKey: rootNavigatorKey,
                    builder: (context, state) => TaskFormScreen(
                      initialGroup: state.extra is OrganizationItem
                          ? state.extra as OrganizationItem
                          : null,
                      initialDueAt: state.extra is DateTime
                          ? state.extra as DateTime
                          : null,
                    ),
                  ),
                  GoRoute(
                    path: ':id',
                    parentNavigatorKey: rootNavigatorKey,
                    builder: (context, state) => TaskDetailScreen(
                      taskId:
                          int.tryParse(state.pathParameters['id'] ?? '') ?? -1,
                    ),
                    routes: [
                      GoRoute(
                        path: 'edit',
                        parentNavigatorKey: rootNavigatorKey,
                        builder: (context, state) => TaskEditScreen(
                          taskId:
                              int.tryParse(state.pathParameters['id'] ?? '') ??
                              -1,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/schedule',
                name: 'schedule',
                builder: (context, state) => const ScheduleScreen(),
                routes: [
                  GoRoute(
                    path: 'new',
                    parentNavigatorKey: rootNavigatorKey,
                    builder: (context, state) =>
                        const ClassScheduleFormScreen(),
                  ),
                  GoRoute(
                    path: ':id/edit',
                    parentNavigatorKey: rootNavigatorKey,
                    builder: (context, state) => ClassScheduleEditScreen(
                      scheduleId:
                          int.tryParse(state.pathParameters['id'] ?? '') ?? -1,
                    ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/settings',
                name: 'settings',
                builder: (context, state) => const SettingsScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(path: '/planner', redirect: (context, state) => '/schedule'),
      GoRoute(
        path: '/backup',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const BackupScreen(),
      ),
      GoRoute(
        path: '/brightspace',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const BrightspaceScreen(),
        routes: [
          GoRoute(
            path: 'login',
            parentNavigatorKey: rootNavigatorKey,
            builder: (context, state) => BrightspaceLoginScreen(
              origin: state.extra is String ? state.extra as String : '',
            ),
          ),
          GoRoute(
            path: 'courses',
            parentNavigatorKey: rootNavigatorKey,
            builder: (context, state) => const BrightspaceCoursesScreen(),
          ),
        ],
      ),
      GoRoute(
        path: '/organization',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => OrganizationScreen(
          initialKind: state.extra is OrganizationKind
              ? state.extra as OrganizationKind
              : null,
        ),
        routes: [
          GoRoute(
            path: ':kind/:id',
            parentNavigatorKey: rootNavigatorKey,
            builder: (context, state) => OrganizationTasksScreen(
              kind: OrganizationKind.values
                  .where((kind) => kind.name == state.pathParameters['kind'])
                  .firstOrNull,
              groupId: int.tryParse(state.pathParameters['id'] ?? '') ?? -1,
            ),
          ),
        ],
      ),
    ],
  );

  ref.onDispose(router.dispose);
  return router;
});

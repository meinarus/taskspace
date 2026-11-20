import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../ui/features/tasks/views/task_detail_screen.dart';
import '../ui/features/tasks/views/task_edit_screen.dart';
import '../ui/features/tasks/views/task_form_screen.dart';
import '../ui/features/tasks/views/task_list_screen.dart';
import '../ui/features/organization/views/organization_screen.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        name: 'tasks',
        builder: (context, state) => const TaskListScreen(),
        routes: [
          GoRoute(
            path: 'organization',
            builder: (context, state) => const OrganizationScreen(),
          ),
          GoRoute(
            path: 'tasks/new',
            builder: (context, state) => const TaskFormScreen(),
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

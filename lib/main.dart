import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'data/services/brightspace_sync_scheduler.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await WorkmanagerBrightspaceSyncScheduler.initialize();
  runApp(const ProviderScope(child: TaskspaceApp()));
}

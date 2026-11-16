import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskspace/app/app.dart';

void main() {
  testWidgets('App starts at the home route', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: TaskspaceApp()));
    await tester.pumpAndSettle();

    expect(find.text('Taskspace'), findsOneWidget);
    expect(find.text('Your student planner'), findsOneWidget);
    expect(find.byType(Scaffold), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskspace/app/app.dart';
import 'package:taskspace/app/providers.dart';
import 'package:taskspace/domain/models/app_preferences.dart';
import 'package:taskspace/domain/models/task_organization.dart';
import 'package:taskspace/ui/core/theme/app_theme.dart';
import 'package:taskspace/ui/features/organization/view_models/organization_providers.dart';
import 'package:taskspace/ui/features/schedule/view_models/schedule_providers.dart';
import 'package:taskspace/ui/features/tasks/view_models/task_providers.dart';

import '../../../support/memory_organization_repository.dart';
import '../../../support/memory_preferences_repository.dart';
import '../../../support/memory_schedule_repository.dart';
import '../../../support/memory_task_repository.dart';

double _relativeLuminance(Color color) {
  double linear(double channel) => channel <= 0.03928
      ? channel / 12.92
      : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();

  return 0.2126 * linear(color.r) +
      0.7152 * linear(color.g) +
      0.0722 * linear(color.b);
}

double _contrastRatio(Color foreground, Color background) {
  final hi = math.max(
    _relativeLuminance(foreground),
    _relativeLuminance(background),
  );
  final lo = math.min(
    _relativeLuminance(foreground),
    _relativeLuminance(background),
  );
  return (hi + 0.05) / (lo + 0.05);
}

TextStyle _renderedLabelStyle(WidgetTester tester, String text) {
  final richFinder = find.descendant(
    of: find.text(text),
    matching: find.byType(RichText),
  );
  final rich = tester.widget<RichText>(richFinder.first);
  return (rich.text as TextSpan).style!;
}

void main() {
  for (final entry in [
    ('light', AppTheme.light, TaskspaceColors.light),
    ('dark', AppTheme.dark, TaskspaceColors.dark),
  ]) {
    final name = entry.$1;
    final theme = entry.$2;
    final tokens = entry.$3;
    final colors = theme.colorScheme;

    group('AppTheme.$name', () {
      testWidgets('renders readable chip labels across all chip variants', (
        tester,
      ) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: Column(
                children: [
                  ChoiceChip(
                    label: const Text('Choice selected'),
                    selected: true,
                    onSelected: (_) {},
                  ),
                  ChoiceChip(
                    label: const Text('Choice unselected'),
                    selected: false,
                    onSelected: (_) {},
                  ),
                  const ChoiceChip(
                    label: Text('Choice disabled'),
                    selected: false,
                    onSelected: null,
                  ),
                  FilterChip(
                    label: const Text('Filter selected'),
                    selected: true,
                    onSelected: (_) {},
                  ),
                  FilterChip(
                    label: const Text('Filter unselected'),
                    selected: false,
                    onSelected: (_) {},
                  ),
                  InputChip(
                    label: const Text('Input selected'),
                    selected: true,
                    onPressed: () {},
                  ),
                  InputChip(
                    label: const Text('Input unselected'),
                    selected: false,
                    onPressed: () {},
                  ),
                  const Chip(label: Text('Plain chip')),
                ],
              ),
            ),
          ),
        );

        for (final label in [
          'Choice selected',
          'Filter selected',
          'Input selected',
        ]) {
          final style = _renderedLabelStyle(tester, label);
          expect(style.color, colors.onPrimaryContainer);
          expect(style.fontSize, isNotNull);
          expect(
            _contrastRatio(style.color!, colors.primaryContainer),
            greaterThanOrEqualTo(4.5),
          );
        }

        for (final label in [
          'Choice unselected',
          'Filter unselected',
          'Input unselected',
          'Plain chip',
        ]) {
          final style = _renderedLabelStyle(tester, label);
          expect(style.color, colors.onSurface);
          expect(style.fontSize, isNotNull);
          expect(
            _contrastRatio(style.color!, tokens.card),
            greaterThanOrEqualTo(4.5),
          );
        }

        final disabledStyle = _renderedLabelStyle(tester, 'Choice disabled');
        expect(disabledStyle.color, colors.onSurface.withValues(alpha: 0.38));
        expect(disabledStyle.fontSize, isNotNull);
      });

      test('maintains accessible contrast on switches and checkboxes', () {
        final unselectedThumb = theme.switchTheme.thumbColor!.resolve(const {});
        final unselectedTrack = theme.switchTheme.trackColor!.resolve(const {});
        final unselectedOutline = theme.switchTheme.trackOutlineColor!.resolve(
          const {},
        );
        expect(unselectedThumb, isNotNull);
        expect(unselectedTrack, isNotNull);
        expect(unselectedOutline, isNotNull);
        expect(
          _contrastRatio(unselectedThumb!, unselectedTrack!),
          greaterThanOrEqualTo(3.0),
        );

        final uncheckedCheckboxSide =
            WidgetStateProperty.resolveAs<BorderSide?>(
              theme.checkboxTheme.side,
              const {},
            );
        final checkedCheckboxSide = WidgetStateProperty.resolveAs<BorderSide?>(
          theme.checkboxTheme.side,
          const {WidgetState.selected},
        );
        final disabledCheckboxSide = WidgetStateProperty.resolveAs<BorderSide?>(
          theme.checkboxTheme.side,
          const {WidgetState.disabled},
        );
        expect(uncheckedCheckboxSide, isNotNull);
        expect(
          _contrastRatio(uncheckedCheckboxSide!.color, tokens.card),
          greaterThanOrEqualTo(3.0),
        );
        expect(checkedCheckboxSide?.color, Colors.transparent);
        expect(
          disabledCheckboxSide?.color,
          colors.onSurface.withValues(alpha: 0.38),
        );
      });

      test('distinguishes selected and unselected time picker fields', () {
        final selectedBg = WidgetStateProperty.resolveAs<Color?>(
          theme.timePickerTheme.hourMinuteColor,
          const {WidgetState.selected},
        );
        final unselectedBg = WidgetStateProperty.resolveAs<Color?>(
          theme.timePickerTheme.hourMinuteColor,
          const {},
        );
        final selectedFg = WidgetStateProperty.resolveAs<Color?>(
          theme.timePickerTheme.hourMinuteTextColor,
          const {WidgetState.selected},
        );
        final unselectedFg = WidgetStateProperty.resolveAs<Color?>(
          theme.timePickerTheme.hourMinuteTextColor,
          const {},
        );

        expect(selectedBg, colors.primaryContainer);
        expect(unselectedBg, tokens.subtleSurface);
        expect(selectedBg, isNot(unselectedBg));
        expect(
          _contrastRatio(selectedFg!, selectedBg!),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrastRatio(unselectedFg!, unselectedBg!),
          greaterThanOrEqualTo(4.5),
        );
      });

      test('dims disabled floating input labels', () {
        final disabledLabel = WidgetStateProperty.resolveAs<TextStyle?>(
          theme.inputDecorationTheme.floatingLabelStyle,
          const {WidgetState.disabled},
        );
        expect(disabledLabel?.color, colors.onSurface.withValues(alpha: 0.38));
      });

      test('matches system UI overlay icon brightness to theme brightness', () {
        final expectedIcons = theme.brightness == Brightness.dark
            ? Brightness.light
            : Brightness.dark;
        final overlay = AppTheme.systemOverlayStyleFor(theme.brightness);
        expect(overlay.statusBarIconBrightness, expectedIcons);
        expect(overlay.systemNavigationBarIconBrightness, expectedIcons);
        expect(overlay.statusBarBrightness, theme.brightness);
        expect(theme.appBarTheme.systemOverlayStyle, overlay);
      });
    });
  }

  testWidgets('AppShell applies light system overlay style on Home tab', (
    tester,
  ) async {
    final prefsRepo = MemoryPreferencesRepository(
      const AppPreferences(themePreference: AppThemePreference.light),
    );
    final organization = MemoryOrganizationRepository();
    final tasks = MemoryTaskRepository();
    final schedules = MemoryScheduleRepository(organization);
    addTearDown(prefsRepo.close);
    addTearDown(organization.close);
    addTearDown(tasks.close);
    addTearDown(schedules.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preferencesRepositoryProvider.overrideWithValue(prefsRepo),
          taskRepositoryProvider.overrideWithValue(tasks),
          scheduleRepositoryProvider.overrideWithValue(schedules),
          tasksProvider.overrideWith((ref) => Stream.value(const [])),
          schedulesProvider.overrideWith((ref) => Stream.value(const [])),
          organizationCatalogProvider.overrideWith(
            (ref) => Stream.value(const OrganizationCatalog()),
          ),
        ],
        child: const TaskspaceApp(),
      ),
    );
    await tester.pumpAndSettle();

    final regions = tester
        .widgetList<AnnotatedRegion<SystemUiOverlayStyle>>(
          find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
        )
        .map((region) => region.value)
        .toList();
    expect(regions, contains(AppTheme.systemOverlayStyleFor(Brightness.light)));
  });
}

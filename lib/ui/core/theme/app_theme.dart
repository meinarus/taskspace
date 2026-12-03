import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

@immutable
class TaskspaceColors extends ThemeExtension<TaskspaceColors> {
  const TaskspaceColors({
    required this.canvas,
    required this.card,
    required this.cardBorder,
    required this.subtleSurface,
    required this.highPriorityBg,
    required this.highPriorityFg,
    required this.mediumPriorityBg,
    required this.mediumPriorityFg,
    required this.lowPriorityBg,
    required this.lowPriorityFg,
    required this.activeHighlightBg,
    required this.activeHighlightBorder,
    required this.successBg,
    required this.successFg,
    required this.warningBg,
    required this.warningFg,
    required this.subjectPalette,
  });

  final Color canvas;
  final Color card;
  final Color cardBorder;
  final Color subtleSurface;
  final Color highPriorityBg;
  final Color highPriorityFg;
  final Color mediumPriorityBg;
  final Color mediumPriorityFg;
  final Color lowPriorityBg;
  final Color lowPriorityFg;
  final Color activeHighlightBg;
  final Color activeHighlightBorder;
  final Color successBg;
  final Color successFg;
  final Color warningBg;
  final Color warningFg;
  final List<Color> subjectPalette;

  static const light = TaskspaceColors(
    canvas: Color(0xFFF6F7FA),
    card: Color(0xFFFFFFFF),
    cardBorder: Color(0xFFE5E8F0),
    subtleSurface: Color(0xFFEEF1F7),
    highPriorityBg: Color(0xFFFCEAEA),
    highPriorityFg: Color(0xFF9F121A),
    mediumPriorityBg: Color(0xFFEAF0FA),
    mediumPriorityFg: Color(0xFF284B7A),
    lowPriorityBg: Color(0xFFF0F2F6),
    lowPriorityFg: Color(0xFF555E6E),
    activeHighlightBg: Color(0xFFFDF3F3),
    activeHighlightBorder: Color(0xFFF0C7CA),
    successBg: Color(0xFFE9F8EF),
    successFg: Color(0xFF146C43),
    warningBg: Color(0xFFFEF4E3),
    warningFg: Color(0xFF9A5B00),
    subjectPalette: [
      Color(0xFF8C0D16),
      Color(0xFF245299),
      Color(0xFF116A63),
      Color(0xFF9A520B),
      Color(0xFF5E359B),
      Color(0xFFA6265E),
      Color(0xFF1E703D),
      Color(0xFF4C5A6E),
    ],
  );

  static const dark = TaskspaceColors(
    canvas: Color(0xFF0F1115),
    card: Color(0xFF181B21),
    cardBorder: Color(0xFF2A2F3A),
    subtleSurface: Color(0xFF212630),
    highPriorityBg: Color(0xFF3E181C),
    highPriorityFg: Color(0xFFFFB3B6),
    mediumPriorityBg: Color(0xFF1B2B42),
    mediumPriorityFg: Color(0xFFA8C8F5),
    lowPriorityBg: Color(0xFF252933),
    lowPriorityFg: Color(0xFFB3BAC8),
    activeHighlightBg: Color(0xFF2A1619),
    activeHighlightBorder: Color(0xFF63282F),
    successBg: Color(0xFF143123),
    successFg: Color(0xFF8BE2B0),
    warningBg: Color(0xFF362811),
    warningFg: Color(0xFFF6CB7B),
    subjectPalette: [
      Color(0xFFF08A8F),
      Color(0xFF8AB4F8),
      Color(0xFF6DD5C9),
      Color(0xFFF3B76B),
      Color(0xFFC5A3F7),
      Color(0xFFF28EBA),
      Color(0xFF81D89F),
      Color(0xFFA6B2C6),
    ],
  );

  Color subjectColor(int? subjectId) {
    if (subjectId == null) return subjectPalette.last;
    return subjectPalette[subjectId.abs() % subjectPalette.length];
  }

  static TaskspaceColors of(BuildContext context) {
    final ext = Theme.of(context).extension<TaskspaceColors>();
    if (ext != null) return ext;
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }

  @override
  TaskspaceColors copyWith({
    Color? canvas,
    Color? card,
    Color? cardBorder,
    Color? subtleSurface,
    Color? highPriorityBg,
    Color? highPriorityFg,
    Color? mediumPriorityBg,
    Color? mediumPriorityFg,
    Color? lowPriorityBg,
    Color? lowPriorityFg,
    Color? activeHighlightBg,
    Color? activeHighlightBorder,
    Color? successBg,
    Color? successFg,
    Color? warningBg,
    Color? warningFg,
    List<Color>? subjectPalette,
  }) => TaskspaceColors(
    canvas: canvas ?? this.canvas,
    card: card ?? this.card,
    cardBorder: cardBorder ?? this.cardBorder,
    subtleSurface: subtleSurface ?? this.subtleSurface,
    highPriorityBg: highPriorityBg ?? this.highPriorityBg,
    highPriorityFg: highPriorityFg ?? this.highPriorityFg,
    mediumPriorityBg: mediumPriorityBg ?? this.mediumPriorityBg,
    mediumPriorityFg: mediumPriorityFg ?? this.mediumPriorityFg,
    lowPriorityBg: lowPriorityBg ?? this.lowPriorityBg,
    lowPriorityFg: lowPriorityFg ?? this.lowPriorityFg,
    activeHighlightBg: activeHighlightBg ?? this.activeHighlightBg,
    activeHighlightBorder: activeHighlightBorder ?? this.activeHighlightBorder,
    successBg: successBg ?? this.successBg,
    successFg: successFg ?? this.successFg,
    warningBg: warningBg ?? this.warningBg,
    warningFg: warningFg ?? this.warningFg,
    subjectPalette: subjectPalette ?? this.subjectPalette,
  );

  @override
  TaskspaceColors lerp(TaskspaceColors? other, double t) {
    if (other == null) return this;
    return TaskspaceColors(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      card: Color.lerp(card, other.card, t)!,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t)!,
      subtleSurface: Color.lerp(subtleSurface, other.subtleSurface, t)!,
      highPriorityBg: Color.lerp(highPriorityBg, other.highPriorityBg, t)!,
      highPriorityFg: Color.lerp(highPriorityFg, other.highPriorityFg, t)!,
      mediumPriorityBg: Color.lerp(
        mediumPriorityBg,
        other.mediumPriorityBg,
        t,
      )!,
      mediumPriorityFg: Color.lerp(
        mediumPriorityFg,
        other.mediumPriorityFg,
        t,
      )!,
      lowPriorityBg: Color.lerp(lowPriorityBg, other.lowPriorityBg, t)!,
      lowPriorityFg: Color.lerp(lowPriorityFg, other.lowPriorityFg, t)!,
      activeHighlightBg: Color.lerp(
        activeHighlightBg,
        other.activeHighlightBg,
        t,
      )!,
      activeHighlightBorder: Color.lerp(
        activeHighlightBorder,
        other.activeHighlightBorder,
        t,
      )!,
      successBg: Color.lerp(successBg, other.successBg, t)!,
      successFg: Color.lerp(successFg, other.successFg, t)!,
      warningBg: Color.lerp(warningBg, other.warningBg, t)!,
      warningFg: Color.lerp(warningFg, other.warningFg, t)!,
      subjectPalette: t < 0.5 ? subjectPalette : other.subjectPalette,
    );
  }
}

abstract final class AppTheme {
  static const crimson = Color(0xFF7A0008);
  static const darkCrimson = Color(0xFFF28B8F);

  static final light = _build(Brightness.light);
  static final dark = _build(Brightness.dark);

  static SystemUiOverlayStyle systemOverlayStyleFor(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final tokens = isDark ? TaskspaceColors.dark : TaskspaceColors.light;
    final iconBrightness = isDark ? Brightness.light : Brightness.dark;
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: iconBrightness,
      statusBarBrightness: brightness,
      systemNavigationBarColor: tokens.card,
      systemNavigationBarIconBrightness: iconBrightness,
      systemNavigationBarDividerColor: tokens.cardBorder,
    );
  }

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final tokens = isDark ? TaskspaceColors.dark : TaskspaceColors.light;
    final overlayStyle = systemOverlayStyleFor(brightness);

    final baseScheme = ColorScheme.fromSeed(
      seedColor: crimson,
      brightness: brightness,
    );

    final colorScheme = isDark
        ? baseScheme.copyWith(
            primary: darkCrimson,
            onPrimary: const Color(0xFF470408),
            primaryContainer: const Color(0xFF5C1117),
            onPrimaryContainer: const Color(0xFFFFDADA),
            surface: tokens.canvas,
            onSurface: const Color(0xFFF1F3F7),
            onSurfaceVariant: const Color(0xFF9EA5B5),
            surfaceContainerLowest: const Color(0xFF0B0D10),
            surfaceContainerLow: tokens.card,
            surfaceContainer: tokens.subtleSurface,
            surfaceContainerHigh: const Color(0xFF282D38),
            surfaceContainerHighest: const Color(0xFF313744),
            outline: const Color(0xFF4A5161),
            outlineVariant: tokens.cardBorder,
            error: const Color(0xFFFF8989),
            onError: const Color(0xFF4E0B0E),
            errorContainer: const Color(0xFF5B171B),
            onErrorContainer: const Color(0xFFFFDADA),
          )
        : baseScheme.copyWith(
            primary: crimson,
            onPrimary: Colors.white,
            primaryContainer: const Color(0xFFFBE9EA),
            onPrimaryContainer: const Color(0xFF5C0006),
            surface: tokens.canvas,
            onSurface: const Color(0xFF14171F),
            onSurfaceVariant: const Color(0xFF5D6472),
            surfaceContainerLowest: Colors.white,
            surfaceContainerLow: tokens.card,
            surfaceContainer: tokens.subtleSurface,
            surfaceContainerHigh: const Color(0xFFE5EAF3),
            surfaceContainerHighest: const Color(0xFFDCE2EE),
            outline: const Color(0xFFC2C8D6),
            outlineVariant: tokens.cardBorder,
            error: const Color(0xFFB42318),
            onError: Colors.white,
            errorContainer: const Color(0xFFFEE4E2),
            onErrorContainer: const Color(0xFF7A271A),
          );

    final base = ThemeData(useMaterial3: true, colorScheme: colorScheme);
    final textTheme = base.textTheme.copyWith(
      headlineSmall: base.textTheme.headlineSmall?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        color: colorScheme.onSurface,
      ),
      titleLarge: base.textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
        color: colorScheme.onSurface,
      ),
      titleMedium: base.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
        color: colorScheme.onSurface,
      ),
      titleSmall: base.textTheme.titleSmall?.copyWith(
        fontWeight: FontWeight.w600,
        color: colorScheme.onSurface,
      ),
      labelLarge: base.textTheme.labelLarge?.copyWith(
        fontWeight: FontWeight.w600,
      ),
    );

    return base.copyWith(
      scaffoldBackgroundColor: tokens.canvas,
      canvasColor: tokens.card,
      textTheme: textTheme,
      extensions: [tokens],
      appBarTheme: AppBarTheme(
        backgroundColor: tokens.canvas,
        foregroundColor: colorScheme.onSurface,
        systemOverlayStyle: overlayStyle,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.headlineSmall?.copyWith(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
          color: colorScheme.onSurface,
        ),
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        color: tokens.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: tokens.cardBorder),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: tokens.cardBorder,
        thickness: 1,
        space: 1,
      ),
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        iconColor: colorScheme.onSurfaceVariant,
        selectedColor: colorScheme.primary,
        selectedTileColor: colorScheme.primaryContainer.withValues(alpha: 0.45),
      ),
      tabBarTheme: TabBarThemeData(
        indicatorColor: colorScheme.primary,
        labelColor: colorScheme.primary,
        unselectedLabelColor: colorScheme.onSurfaceVariant,
        dividerColor: tokens.cardBorder,
        indicatorSize: TabBarIndicatorSize.label,
        labelStyle: textTheme.labelLarge,
        unselectedLabelStyle: textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w500,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: tokens.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 68,
        indicatorColor: colorScheme.primaryContainer,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 22,
            color: selected
                ? colorScheme.primary
                : colorScheme.onSurfaceVariant,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return textTheme.labelSmall?.copyWith(
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected
                ? colorScheme.primary
                : colorScheme.onSurfaceVariant,
          );
        }),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return colorScheme.primaryContainer;
            }
            return tokens.card;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return colorScheme.onSurface.withValues(alpha: 0.38);
            }
            if (states.contains(WidgetState.selected)) {
              return colorScheme.onPrimaryContainer;
            }
            return colorScheme.onSurfaceVariant;
          }),
          iconColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return colorScheme.onSurface.withValues(alpha: 0.38);
            }
            if (states.contains(WidgetState.selected)) {
              return colorScheme.primary;
            }
            return colorScheme.onSurfaceVariant;
          }),
          side: WidgetStatePropertyAll(BorderSide(color: tokens.cardBorder)),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          textStyle: WidgetStateProperty.resolveWith((states) {
            final selected = states.contains(WidgetState.selected);
            return textTheme.labelMedium?.copyWith(
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            );
          }),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          ),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.standard,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colorScheme.primary,
        foregroundColor: colorScheme.onPrimary,
        elevation: 0,
        highlightElevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        shape: const StadiumBorder(side: BorderSide.none),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: const StadiumBorder(),
          side: BorderSide(color: tokens.cardBorder),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: const StadiumBorder(),
          textStyle: textTheme.labelLarge,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: tokens.subtleSurface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        floatingLabelStyle: WidgetStateTextStyle.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return TextStyle(
              color: colorScheme.onSurface.withValues(alpha: 0.38),
            );
          }
          if (states.contains(WidgetState.error)) {
            return TextStyle(color: colorScheme.error);
          }
          if (states.contains(WidgetState.focused)) {
            return TextStyle(
              color: colorScheme.primary,
              fontWeight: FontWeight.w600,
            );
          }
          return TextStyle(color: colorScheme.onSurfaceVariant);
        }),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: tokens.cardBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: tokens.cardBorder),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: tokens.cardBorder.withValues(alpha: 0.6),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colorScheme.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colorScheme.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colorScheme.error, width: 1.5),
        ),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(tokens.card),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          elevation: const WidgetStatePropertyAll(3),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(vertical: 6),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: tokens.cardBorder),
            ),
          ),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: tokens.card,
        surfaceTintColor: Colors.transparent,
        elevation: 3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: tokens.cardBorder),
        ),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: tokens.subtleSurface,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 14,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: tokens.cardBorder),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: tokens.cardBorder),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: colorScheme.primary, width: 1.5),
          ),
        ),
        menuStyle: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(tokens.card),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          elevation: const WidgetStatePropertyAll(3),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: tokens.cardBorder),
            ),
          ),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        pressElevation: 0,
        color: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return tokens.subtleSurface.withValues(alpha: 0.6);
          }
          if (states.contains(WidgetState.selected)) {
            return colorScheme.primaryContainer;
          }
          return tokens.card;
        }),
        side: WidgetStateBorderSide.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return BorderSide(color: tokens.cardBorder.withValues(alpha: 0.6));
          }
          if (states.contains(WidgetState.selected)) {
            return BorderSide(
              color: colorScheme.primary.withValues(alpha: 0.35),
            );
          }
          return BorderSide(color: tokens.cardBorder);
        }),
        selectedColor: colorScheme.primaryContainer,
        backgroundColor: tokens.card,
        checkmarkColor: colorScheme.primary,
        deleteIconColor: colorScheme.onSurfaceVariant,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        labelStyle: (textTheme.labelMedium ?? const TextStyle()).copyWith(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: WidgetStateColor.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return colorScheme.onSurface.withValues(alpha: 0.38);
            }
            if (states.contains(WidgetState.selected)) {
              return colorScheme.onPrimaryContainer;
            }
            return colorScheme.onSurface;
          }),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: tokens.card,
        modalBackgroundColor: tokens.card,
        surfaceTintColor: Colors.transparent,
        clipBehavior: Clip.antiAlias,
        dragHandleColor: tokens.cardBorder,
        dragHandleSize: const Size(36, 4),
        constraints: const BoxConstraints(maxWidth: 640),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: tokens.card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: tokens.card,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: colorScheme.primary,
        headerForegroundColor: colorScheme.onPrimary,
        dividerColor: tokens.cardBorder,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: tokens.card,
        dialBackgroundColor: tokens.subtleSurface,
        hourMinuteColor: WidgetStateColor.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return colorScheme.primaryContainer;
          }
          return tokens.subtleSurface;
        }),
        hourMinuteTextColor: WidgetStateColor.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return colorScheme.onPrimaryContainer;
          }
          return colorScheme.onSurface;
        }),
        hourMinuteShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        dayPeriodColor: WidgetStateColor.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return colorScheme.primaryContainer;
          }
          return Colors.transparent;
        }),
        dayPeriodTextColor: WidgetStateColor.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return colorScheme.onPrimaryContainer;
          }
          return colorScheme.onSurfaceVariant;
        }),
        dayPeriodBorderSide: BorderSide(color: tokens.cardBorder),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        side: WidgetStateBorderSide.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const BorderSide(color: Colors.transparent, width: 1.5);
          }
          if (states.contains(WidgetState.disabled)) {
            return BorderSide(
              color: colorScheme.onSurface.withValues(alpha: 0.38),
              width: 1.5,
            );
          }
          if (states.contains(WidgetState.error)) {
            return BorderSide(color: colorScheme.error, width: 1.5);
          }
          return BorderSide(color: colorScheme.onSurfaceVariant, width: 1.5);
        }),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            if (states.contains(WidgetState.selected)) {
              return colorScheme.surface;
            }
            return colorScheme.onSurface.withValues(alpha: 0.38);
          }
          if (states.contains(WidgetState.selected)) {
            return colorScheme.onPrimary;
          }
          return colorScheme.onSurfaceVariant;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            if (states.contains(WidgetState.selected)) {
              return colorScheme.onSurface.withValues(alpha: 0.12);
            }
            return tokens.subtleSurface.withValues(alpha: 0.5);
          }
          if (states.contains(WidgetState.selected)) {
            return colorScheme.primary;
          }
          return tokens.subtleSurface;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return Colors.transparent;
          }
          if (states.contains(WidgetState.disabled)) {
            return colorScheme.onSurface.withValues(alpha: 0.12);
          }
          return colorScheme.onSurfaceVariant.withValues(alpha: 0.55);
        }),
      ),
    );
  }
}

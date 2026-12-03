import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../domain/models/planner_task.dart';
import '../theme/app_theme.dart';

class TaskspaceCard extends StatelessWidget {
  const TaskspaceCard({
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.backgroundColor,
    this.borderColor,
    this.radius = 18,
    this.onTap,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? backgroundColor;
  final Color? borderColor;
  final double radius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = TaskspaceColors.of(context);
    final borderRadius = BorderRadius.circular(radius);
    final surface = Material(
      color: backgroundColor ?? tokens.card,
      shape: RoundedRectangleBorder(
        borderRadius: borderRadius,
        side: BorderSide(color: borderColor ?? tokens.cardBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? Padding(padding: padding, child: child)
          : InkWell(
              onTap: onTap,
              borderRadius: borderRadius,
              child: Padding(padding: padding, child: child),
            ),
    );
    return surface;
  }
}

class StatusPill extends StatelessWidget {
  const StatusPill({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    this.icon,
    this.dotColor,
    this.compact = false,
    super.key,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final IconData? icon;
  final Color? dotColor;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 3 : 4,
      ),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dotColor != null) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 5),
          ],
          if (icon != null) ...[
            Icon(icon, size: 12, color: foregroundColor),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: foregroundColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class PriorityPill extends StatelessWidget {
  const PriorityPill({required this.priority, this.compact = true, super.key});

  final TaskPriority priority;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tokens = TaskspaceColors.of(context);
    final (bg, fg) = switch (priority) {
      TaskPriority.high => (tokens.highPriorityBg, tokens.highPriorityFg),
      TaskPriority.medium => (tokens.mediumPriorityBg, tokens.mediumPriorityFg),
      TaskPriority.low => (tokens.lowPriorityBg, tokens.lowPriorityFg),
    };
    return StatusPill(
      label: priority.label,
      backgroundColor: bg,
      foregroundColor: fg,
      compact: compact,
    );
  }
}

class SubjectChip extends StatelessWidget {
  const SubjectChip({
    required this.name,
    required this.subjectId,
    this.strikethrough = false,
    super.key,
  });

  final String name;
  final int? subjectId;
  final bool strikethrough;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = TaskspaceColors.of(context);
    final dot = tokens.subjectColor(subjectId);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: tokens.subtleSurface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
                decoration: strikethrough ? TextDecoration.lineThrough : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class SegmentOption<T> {
  const SegmentOption({required this.value, required this.label, this.icon});

  final T value;
  final String label;
  final IconData? icon;
}

class TaskspaceSegmentedControl<T> extends StatelessWidget {
  const TaskspaceSegmentedControl({
    required this.options,
    required this.selected,
    required this.onChanged,
    super.key,
  });

  final List<SegmentOption<T>> options;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: SegmentedButton<T>(
          showSelectedIcon: false,
          segments: [
            for (final option in options)
              ButtonSegment<T>(
                value: option.value,
                icon: option.icon != null ? Icon(option.icon, size: 17) : null,
                label: Text(
                  option.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          selected: {selected},
          onSelectionChanged: (values) {
            if (values.isEmpty) return;
            final next = values.first;
            if (next != selected) {
              HapticFeedback.selectionClick();
              onChanged(next);
            }
          },
        ),
      ),
    );
  }
}

class TaskspaceDropdownField<T> extends StatelessWidget {
  const TaskspaceDropdownField({
    required this.value,
    required this.items,
    required this.onChanged,
    this.decoration = const InputDecoration(),
    this.hint,
    this.fieldKey,
    super.key,
  });

  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final InputDecoration decoration;
  final Widget? hint;
  final Key? fieldKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = TaskspaceColors.of(context);
    return DropdownButtonFormField<T>(
      key: fieldKey,
      initialValue: value,
      isExpanded: true,
      borderRadius: BorderRadius.circular(16),
      dropdownColor: tokens.card,
      elevation: 3,
      menuMaxHeight: 320,
      icon: Icon(
        Icons.keyboard_arrow_down_rounded,
        color: onChanged == null
            ? theme.colorScheme.onSurface.withValues(alpha: 0.38)
            : theme.colorScheme.onSurfaceVariant,
      ),
      hint: hint,
      decoration: decoration,
      items: items,
      onChanged: onChanged,
    );
  }
}

class ResponsiveActionRow extends StatelessWidget {
  const ResponsiveActionRow({
    required this.first,
    required this.second,
    this.spacing = 10,
    this.stackBelowWidth = 280,
    this.stackAboveTextScale = 1.45,
    super.key,
  });

  final Widget first;
  final Widget second;
  final double spacing;
  final double stackBelowWidth;
  final double stackAboveTextScale;

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return LayoutBuilder(
      builder: (context, constraints) {
        final shouldStack =
            constraints.maxWidth < stackBelowWidth ||
            textScale > stackAboveTextScale;
        if (shouldStack) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              first,
              SizedBox(height: spacing),
              second,
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: first),
            SizedBox(width: spacing),
            Expanded(child: second),
          ],
        );
      },
    );
  }
}

class SectionHeading extends StatelessWidget {
  const SectionHeading({
    required this.title,
    this.count,
    this.trailing,
    this.accentColor,
    super.key,
  });

  final String title;
  final int? count;
  final Widget? trailing;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = TaskspaceColors.of(context);
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 4,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: accentColor ?? theme.colorScheme.onSurface,
                ),
              ),
            ),
            if (count != null) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: accentColor != null
                      ? accentColor!.withValues(alpha: 0.12)
                      : tokens.subtleSurface,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$count',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: accentColor ?? theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        ),
        ?trailing,
      ],
    );
  }
}

class TaskspaceEmptyCard extends StatelessWidget {
  const TaskspaceEmptyCard({
    required this.icon,
    required this.title,
    this.subtitle,
    this.action,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = TaskspaceColors.of(context);
    return TaskspaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: tokens.subtleSurface,
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              size: 24,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    );
  }
}

class BottomSheetHeader extends StatelessWidget {
  const BottomSheetHeader({required this.title, this.onClose, super.key});

  final String title;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = TaskspaceColors.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 10),
        Container(
          width: 36,
          height: 4,
          decoration: BoxDecoration(
            color: tokens.cardBorder,
            borderRadius: BorderRadius.circular(999),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 8, 4),
          child: Row(
            children: [
              Expanded(child: Text(title, style: theme.textTheme.titleLarge)),
              IconButton(
                tooltip: 'Close',
                onPressed: onClose ?? () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

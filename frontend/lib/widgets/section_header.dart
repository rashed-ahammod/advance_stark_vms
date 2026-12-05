import 'package:flutter/widgets.dart';

import '../config/app_theme.dart';
import '../config/design.dart';

/// A heading, an optional line of context, and whatever acts on the section.
///
/// Having one of these means a title is never just a `Text` with a guessed
/// size: every section on every screen gets the same weight, the same gap
/// underneath, and the same place for its buttons.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    required this.title,
    super.key,
    this.subtitle,
    this.trailing,
    this.count,
  });

  final String title;

  /// One line. If it needs two, it is not a subtitle.
  final String? subtitle;

  /// The section's actions - a filter, an export, an "add".
  final Widget? trailing;

  /// How many rows the section holds, shown beside the title rather than in it,
  /// so the heading stays a heading when the number changes.
  final int? count;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final surfaces = context.surfaces;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(child: Text(title, style: texts.h2)),
                  if (count != null) ...[
                    const SizedBox(width: Gap.sm),
                    _CountPill(count: count!),
                  ],
                ],
              ),
              if (subtitle != null) ...[
                const SizedBox(height: Gap.xs),
                Text(
                  subtitle!,
                  style: texts.muted.copyWith(color: surfaces.inkMuted),
                ),
              ],
            ],
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: Gap.md),
          trailing!,
        ],
      ],
    );
  }
}

class _CountPill extends StatelessWidget {
  const _CountPill({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: surfaces.sunken,
        borderRadius: Corner.pill,
        border: Border.all(color: surfaces.border),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Gap.sm, vertical: 1),
        child: Text(
          '$count',
          style: context.texts.muted.copyWith(
            color: surfaces.inkMuted,
            fontWeight: FontWeight.w600,
            fontFeatures: AppTheme.numericFeatures,
          ),
        ),
      ),
    );
  }
}

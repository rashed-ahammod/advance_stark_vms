import 'package:flutter/widgets.dart';

import '../config/app_theme.dart';
import '../config/design.dart';

/// A label and its value.
///
/// A value that was never recorded is shown as a dash rather than left out:
/// a reader looking for the seating capacity needs to see that nobody has
/// entered one, not have the row quietly disappear.
class Fact {
  const Fact(this.label, this.value);

  final String label;

  /// Already formatted. Null prints as a dash.
  final String? value;
}

/// Facts in columns, as many as the width allows.
///
/// Rows of label-above-value rather than a two-column table: at a phone's
/// width a table puts long values in a column a few letters wide, and the
/// label is what the eye finds first either way.
class FactGrid extends StatelessWidget {
  const FactGrid({required this.facts, super.key, this.minColumnWidth = 150});

  final List<Fact> facts;
  final double minColumnWidth;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final surfaces = context.surfaces;

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = (constraints.maxWidth / minColumnWidth)
            .floor()
            .clamp(1, 4);
        const spacing = Gap.lg;
        final width =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;

        return Wrap(
          spacing: spacing,
          runSpacing: Gap.lg,
          children: [
            for (final fact in facts)
              SizedBox(
                width: width,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fact.label,
                      style: texts.muted.copyWith(color: surfaces.inkMuted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      fact.value ?? '-',
                      style: texts.p.copyWith(
                        fontWeight: FontWeight.w500,
                        color: fact.value == null
                            ? surfaces.inkFaint
                            : surfaces.ink,
                        fontFeatures: AppTheme.numericFeatures,
                      ),
                      maxLines: 2,
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

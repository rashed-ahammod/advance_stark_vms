import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/app_colors.dart';
import '../config/app_theme.dart';
import '../config/design.dart';

/// A labelled input, with room under it for what went wrong.
///
/// The error sits below the field rather than replacing the label, so the
/// reader can still see what the box is for while being told what is wrong
/// with it. It wears the critical tone's text colour and an icon, never colour
/// alone.
class LabelledField extends StatelessWidget {
  const LabelledField({
    required this.label,
    required this.child,
    super.key,
    this.error,
  });

  final String label;
  final Widget child;
  final String? error;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: context.texts.small),
        const SizedBox(height: Gap.sm - 2),
        child,
        if (error != null) ...[
          const SizedBox(height: Gap.xs + 2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                LucideIcons.circleAlert,
                size: Measure.iconSm,
                color: context.toneColors(Tone.critical).onTint,
              ),
              const SizedBox(width: Gap.xs + 2),
              Expanded(
                child: Text(
                  error!,
                  style: context.texts.muted.copyWith(
                    color: context.toneColors(Tone.critical).onTint,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

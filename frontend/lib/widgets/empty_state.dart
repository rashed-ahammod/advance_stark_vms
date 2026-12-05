import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/app_theme.dart';
import '../config/design.dart';

/// Nothing here - and why, and what to do about it.
///
/// An empty list is a question the screen has to answer: is the fleet empty, or
/// did my filter exclude everything, or has nothing loaded? The three cases
/// need different words and different buttons, so this widget never guesses
/// them - the caller says which it is by choosing a constructor.
class EmptyState extends StatelessWidget {
  const EmptyState({
    required this.title,
    required this.message,
    super.key,
    this.icon = LucideIcons.inbox,
    this.action,
  });

  /// Nothing has been added yet. The action is "add the first one".
  const EmptyState.nothingYet({
    required String subject,
    Key? key,
    IconData icon = LucideIcons.inbox,
    Widget? action,
  }) : this(
         title: 'No $subject yet',
         message: 'Once $subject are added they will be listed here.',
         icon: icon,
         action: action,
         key: key,
       );

  /// There is data, but the filters excluded all of it - a different problem,
  /// with a different fix, and the one case where an empty screen is the
  /// reader's own doing.
  const EmptyState.noMatches({Key? key, Widget? action})
    : this(
        title: 'Nothing matches those filters',
        message: 'Try a wider search, or clear the filters to see everything.',
        icon: LucideIcons.searchX,
        action: action,
        key: key,
      );

  final String title;
  final String message;
  final IconData icon;

  /// Usually a button. Omitted where there is genuinely nothing to do.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final surfaces = context.surfaces;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: Measure.card),
        child: Padding(
          padding: const EdgeInsets.all(Gap.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: surfaces.sunken,
                  borderRadius: Corner.card,
                  border: Border.all(color: surfaces.border),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(Gap.md),
                  child: Icon(
                    icon,
                    size: Measure.iconLg,
                    color: surfaces.inkFaint,
                  ),
                ),
              ),
              const SizedBox(height: Gap.lg),
              Text(title, style: texts.h3, textAlign: TextAlign.center),
              const SizedBox(height: Gap.sm),
              Text(
                message,
                style: texts.muted.copyWith(color: surfaces.inkMuted),
                textAlign: TextAlign.center,
              ),
              if (action != null) ...[
                const SizedBox(height: Gap.lg),
                action!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

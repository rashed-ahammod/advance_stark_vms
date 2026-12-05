import 'package:flutter/widgets.dart';

import '../config/app_theme.dart';
import '../config/design.dart';

/// The frame every section's screen is built in.
///
/// It owns the three things that must not be decided per screen: the padding
/// (which comes from the layout), the maximum content width (so a dashboard on
/// a 2560px monitor does not stretch into a single unreadable row), and where
/// the title and the section's actions sit. A screen supplies its content and
/// nothing else, so no two sections can drift apart.
///
/// Scrolling is the page's job rather than the content's, so a short page does
/// not scroll and a long one does, without each screen wrapping itself in a
/// `SingleChildScrollView` and getting the padding slightly different.
class AppPage extends StatelessWidget {
  const AppPage({
    required this.title,
    required this.child,
    super.key,
    this.subtitle,
    this.actions = const [],
    this.scrollable = true,
    this.maxWidth = Measure.page,
  });

  final String title;

  /// One line saying what the page is for, or what the numbers cover.
  final String? subtitle;

  /// Filters, exports, "add" - laid out in a row on a wide screen and wrapped
  /// onto their own line when they will not fit.
  final List<Widget> actions;

  /// Off for a page that manages its own scrolling - a paged list, where the
  /// scroll position is what triggers the next page.
  final bool scrollable;

  final double maxWidth;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final padding = layout.pagePadding;

    final header = _PageHeader(
      title: title,
      subtitle: subtitle,
      actions: actions,
      stacked: layout.isCompact,
    );

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        header,
        SizedBox(height: layout.isCompact ? Gap.lg : Gap.xl),
        // A page that does not scroll as a whole holds something that scrolls
        // itself - a list, usually - and that needs the height left over
        // under the header rather than its own idea of how tall it is.
        if (scrollable) child else Expanded(child: child),
        // Room under the last card: a list that ends flush against the bottom
        // of the window looks cut off, and on a phone the bottom bar would
        // cover it.
        SizedBox(height: padding),
      ],
    );

    final padded = Padding(
      padding: EdgeInsets.fromLTRB(padding, padding, padding, 0),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: content,
        ),
      ),
    );

    if (!scrollable) {
      return padded;
    }
    return SingleChildScrollView(
      // The scrollbar and the overscroll both belong to the page, not to a
      // card inside it.
      primary: false,
      child: padded,
    );
  }
}

class _PageHeader extends StatelessWidget {
  const _PageHeader({
    required this.title,
    required this.subtitle,
    required this.actions,
    required this.stacked,
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;

  /// On a phone the actions go under the title: beside it they would squeeze
  /// the heading to two or three words.
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final surfaces = context.surfaces;

    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: stacked ? texts.h1 : texts.h1Large),
        if (subtitle != null) ...[
          const SizedBox(height: Gap.xs + 2),
          Text(
            subtitle!,
            style: texts.muted.copyWith(color: surfaces.inkMuted),
          ),
        ],
      ],
    );

    if (actions.isEmpty) {
      return heading;
    }

    final actionRow = Wrap(
      spacing: Gap.sm,
      runSpacing: Gap.sm,
      children: actions,
    );

    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          heading,
          const SizedBox(height: Gap.md),
          actionRow,
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: heading),
        const SizedBox(width: Gap.lg),
        actionRow,
      ],
    );
  }
}

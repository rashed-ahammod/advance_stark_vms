import 'package:flutter/widgets.dart';

/// The measurements the whole app is built from.
///
/// Every gap, corner, duration and breakpoint is named here so a screen never
/// invents one. Two screens that each guess 14 pixels of padding look wrong
/// together in a way nobody can point at; two screens that both say
/// [Gap.md] cannot.
class Gap {
  const Gap._();

  /// Between a label and the thing it labels.
  static const double xs = 4;

  /// Inside a chip, between an icon and its text.
  static const double sm = 8;

  /// Between rows of a form; the standard small gap.
  static const double md = 12;

  /// Card padding, and the gap between cards.
  static const double lg = 16;

  /// Between a section and the next.
  static const double xl = 24;

  /// Around the edge of a page on a wide screen.
  static const double xxl = 32;

  /// Above a page's first section, under its title.
  static const double huge = 48;
}

/// Corner radii. Larger shapes take larger radii, so nothing reads as a
/// scaled copy of something else.
class Corner {
  const Corner._();

  /// Chips, badges, small inputs.
  static const Radius sm = Radius.circular(8);

  /// Buttons, fields, list rows.
  static const Radius md = Radius.circular(10);

  /// Cards and panels.
  static const Radius lg = Radius.circular(14);

  /// Sheets and dialogs.
  static const Radius xl = Radius.circular(20);

  static const BorderRadius chip = BorderRadius.all(sm);
  static const BorderRadius control = BorderRadius.all(md);
  static const BorderRadius card = BorderRadius.all(lg);
  static const BorderRadius sheet = BorderRadius.all(xl);

  /// A full pill, for a meter track or a count badge.
  static const BorderRadius pill = BorderRadius.all(Radius.circular(999));
}

/// How long things take, and how they move.
///
/// Three durations only. A UI with nine different timings feels unsteady even
/// when each one is defensible on its own.
class Motion {
  const Motion._();

  /// A hover tint, a pressed state - fast enough to feel like a response
  /// rather than an animation.
  static const Duration fast = Duration(milliseconds: 120);

  /// The default: a card appearing, a value changing, a panel expanding.
  static const Duration base = Duration(milliseconds: 220);

  /// A screen-level change, where the eye needs to follow something across a
  /// distance.
  static const Duration slow = Duration(milliseconds: 340);

  /// Decelerating: things arrive and settle, they do not bounce. A fleet
  /// dashboard is read, not played with.
  static const Curve enter = Curves.easeOutCubic;
  static const Curve exit = Curves.easeInCubic;

  /// For a value counting up to a new figure.
  static const Curve value = Curves.easeOutQuart;

  /// How long each item in a list waits before it appears, so a page of rows
  /// arrives as a sweep rather than all at once. Kept small: eight rows at
  /// 28ms is a quarter of a second in total, not a performance.
  static const Duration stagger = Duration(milliseconds: 28);

  /// Beyond this many rows, stop staggering - a long list would otherwise
  /// take visibly longer to appear the further down it goes.
  static const int maxStaggered = 10;
}

/// Where the layout changes shape.
///
/// Named for what the screen *is*, not for a device: the same app runs on a
/// phone, a tablet and a desktop window that can be any width at all.
enum Layout {
  /// One column, bottom navigation, filters behind a sheet.
  compact,

  /// One wide column with a navigation rail.
  medium,

  /// A rail or sidebar plus room for a detail pane and inline filters.
  expanded;

  static const double mediumFrom = 720;
  static const double expandedFrom = 1140;

  static Layout of(BuildContext context) =>
      forWidth(MediaQuery.sizeOf(context).width);

  static Layout forWidth(double width) {
    if (width >= expandedFrom) {
      return Layout.expanded;
    }
    if (width >= mediumFrom) {
      return Layout.medium;
    }
    return Layout.compact;
  }

  bool get isCompact => this == Layout.compact;
  bool get hasRail => this != Layout.compact;
  bool get hasRoomForDetail => this == Layout.expanded;

  /// Page padding: tighter on a phone, where every pixel of width is content.
  double get pagePadding => switch (this) {
    Layout.compact => Gap.lg,
    Layout.medium => Gap.xl,
    Layout.expanded => Gap.xxl,
  };

  /// Cards across a dashboard row.
  int get statColumns => switch (this) {
    Layout.compact => 2,
    Layout.medium => 3,
    Layout.expanded => 4,
  };
}

/// The widest a column of content is allowed to get.
///
/// Text does not become more readable past about this width; it becomes a
/// tracking exercise for the eye on the way back to the next line.
class Measure {
  const Measure._();

  /// A list or a dashboard.
  static const double page = 1240;

  /// A form or a block of prose.
  static const double reading = 640;

  /// A sign-in card.
  static const double card = 420;

  /// Minimum height of anything that can be tapped.
  static const double tapTarget = 44;

  static const double iconSm = 14;
  static const double iconMd = 18;
  static const double iconLg = 22;
}

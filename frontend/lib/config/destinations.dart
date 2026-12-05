import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// The app's six sections, in the order the navigation shows them.
///
/// One list, used by the rail, the bottom bar, the overflow sheet and the page
/// titles alike. A section added here appears everywhere at once, which is the
/// point: a destination that exists in the rail but not in the bottom bar is
/// a section a phone user cannot reach.
///
/// The order is the order of a working day: what needs attention, then the
/// fleet, then the people, then the paperwork behind them.
enum AppSection {
  dashboard('Dashboard', 'Home', LucideIcons.layoutDashboard),
  vehicles('Vehicles', 'Vehicles', LucideIcons.car),
  drivers('Drivers', 'Drivers', LucideIcons.users),
  documents('Documents', 'Papers', LucideIcons.fileText),
  maintenance('Maintenance', 'Service', LucideIcons.wrench),
  assignments('Assignments', 'Assigned', LucideIcons.clipboardList);

  const AppSection(this.title, this.shortTitle, this.icon);

  /// The page's own heading, and the rail's label.
  final String title;

  /// For the bottom bar, where there is room for one short word.
  final String shortTitle;

  final IconData icon;

  /// The sections the bottom bar shows directly.
  ///
  /// Three, not six. A bottom bar with six items gives each one about 60
  /// pixels on a phone - under the 44px tap target once the label is padded -
  /// and the labels truncate. The rest live behind one more tap, which is the
  /// honest trade: they are the sections reached from a vehicle or a driver
  /// anyway, rather than the ones a person opens the app to see.
  static const List<AppSection> primary = [
    AppSection.dashboard,
    AppSection.vehicles,
    AppSection.drivers,
  ];

  /// The sections behind the bottom bar's overflow.
  static List<AppSection> get secondary =>
      values.where((section) => !primary.contains(section)).toList();

  bool get isPrimary => primary.contains(this);
}

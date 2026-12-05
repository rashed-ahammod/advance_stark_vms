import 'package:flutter/widgets.dart';

import '../config/destinations.dart';
import '../widgets/app_page.dart';
import '../widgets/empty_state.dart';

/// A section that has its place in the shell but not yet its screen.
///
/// Temporary by design, and deliberately one widget rather than six: each of
/// the steps that follows replaces one section with the real thing, and when
/// the last one lands this file goes with it. Keeping it says plainly which
/// sections are built and which are not, instead of a navigation item that
/// leads to a blank page.
class SectionPlaceholder extends StatelessWidget {
  const SectionPlaceholder({required this.section, super.key});

  final AppSection section;

  @override
  Widget build(BuildContext context) {
    return AppPage(
      title: section.title,
      subtitle: 'This section is being built.',
      child: EmptyState(
        title: '${section.title} is not here yet',
        message:
            'The shell, the theme and the data layer are in place; this '
            'screen arrives in its own step.',
        icon: section.icon,
      ),
    );
  }
}

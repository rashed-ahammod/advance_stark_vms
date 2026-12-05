import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/destinations.dart';

/// Which section the shell is showing.
///
/// Held in a provider rather than in the shell's own state so that anything
/// can navigate: an alert on the dashboard sends the reader to the documents
/// section, a vehicle's overview opens its services. A widget deep in a page
/// would otherwise have to be handed a callback through every layer between.
///
/// Not auto-disposed: the shell is always listening while anybody is signed
/// in, and a section that reset to the dashboard because a rebuild briefly
/// unlistened it would lose the reader's place.
class SectionNotifier extends Notifier<AppSection> {
  @override
  AppSection build() => AppSection.dashboard;

  void go(AppSection section) {
    if (state != section) {
      state = section;
    }
  }
}

final sectionProvider = NotifierProvider<SectionNotifier, AppSection>(
  SectionNotifier.new,
);

/// Sends the reader to a section from anywhere, including a pushed page.
///
/// Changing the section alone is not enough on a phone: a vehicle's or a
/// driver's own page is a route pushed over the shell, so the new section
/// would be drawn underneath it and nothing would appear to happen. The pushed
/// page is dismissed first, and only if there is one - in the wide layout the
/// same screen is a pane inside the shell, with nothing to pop.
void goToSection(BuildContext context, WidgetRef ref, AppSection section) {
  ref.read(sectionProvider.notifier).go(section);
  final navigator = Navigator.of(context);
  if (navigator.canPop()) {
    navigator.pop();
  }
}

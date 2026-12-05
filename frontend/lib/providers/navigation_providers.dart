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

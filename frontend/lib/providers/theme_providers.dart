import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce/hive.dart';

import '../repositories/prefs_store.dart';

/// The opened preferences box. Overridden in `main()` once Hive is ready;
/// throwing here means a forgotten override fails loudly at start-up rather
/// than quietly losing every preference.
final prefsBoxProvider = Provider<Box<dynamic>>((ref) {
  throw StateError(
    'prefsBoxProvider must be overridden with an opened Hive box in main().',
  );
});

final prefsStoreProvider = Provider<PrefsStore>(
  (ref) => PrefsStore(ref.watch(prefsBoxProvider)),
);

/// Light, dark or follow the system: restored on start, saved on change.
class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ref.watch(prefsStoreProvider).themeMode;

  Future<void> setMode(ThemeMode mode) async {
    if (mode == state) {
      return;
    }
    // Flip first. Persisting is write-behind and must not hold up the repaint,
    // or the switch would feel like it lags the tap.
    state = mode;
    await ref.read(prefsStoreProvider).setThemeMode(mode);
  }

  /// For the toggle button: resolves `system` against what is on screen now,
  /// so one tap always visibly changes something.
  Future<void> toggle(Brightness current) => setMode(
    current == Brightness.dark ? ThemeMode.light : ThemeMode.dark,
  );
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

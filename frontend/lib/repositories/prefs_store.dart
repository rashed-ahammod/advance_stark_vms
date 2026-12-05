import 'package:flutter/material.dart';
import 'package:hive_ce/hive.dart';

/// Preferences that outlive a session.
///
/// In its own box, apart from the session: signing out must not reset how the
/// app looks.
class PrefsStore {
  const PrefsStore(this._box);

  final Box<dynamic> _box;

  static const String boxName = 'stark_vms_prefs';
  static const String _themeModeKey = 'theme_mode';

  ThemeMode get themeMode {
    return switch (_box.get(_themeModeKey)) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      // Anything else, including a value written by an older version, means
      // "follow the system", which is the right default to fall back to.
      _ => ThemeMode.system,
    };
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    await _box.put(_themeModeKey, mode.name);
  }
}

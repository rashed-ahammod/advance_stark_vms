import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:stark_vms_app/config/app_theme.dart';

/// A widget under the real theme, in the brightness asked for.
///
/// The kit reads everything off the live theme, so a test that wrapped its
/// subject in a bare `Directionality` would be testing a different widget to
/// the one the app runs. Running the same test twice, once per brightness, is
/// how the dark palette stays as true as the light one.
Widget wrapped(Widget child, {Brightness brightness = Brightness.light}) {
  return ShadApp(
    theme: AppTheme.light(),
    darkTheme: AppTheme.dark(),
    themeMode: brightness == Brightness.dark
        ? ThemeMode.dark
        : ThemeMode.light,
    home: ShadAppBuilder(
      child: Align(child: Padding(padding: const EdgeInsets.all(24), child: child)),
    ),
  );
}

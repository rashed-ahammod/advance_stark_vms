import 'package:flutter/material.dart' show Scaffold;
import 'package:flutter/widgets.dart';

import '../config/app_theme.dart';
import '../config/design.dart';
import '../widgets/app_shell.dart' show BrandMark;

/// What is on screen while a stored session is being checked.
///
/// This is a real wait, not a decorative one: the app has a token on disk and
/// is asking the server whether it is still good. It is deliberately quiet -
/// the brand, one line - because the usual outcome is that it is gone in a
/// few hundred milliseconds, and anything more would flash.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key, this.message = 'Restoring your session'});

  final String message;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    return Scaffold(
      backgroundColor: surfaces.page,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const BrandMark(showWords: false),
            const SizedBox(height: Gap.lg),
            Text(
              message,
              style: context.texts.muted.copyWith(color: surfaces.inkMuted),
            ),
          ],
        ),
      ),
    );
  }
}

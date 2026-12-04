import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'config/api_config.dart';

/// The scaffold of the app, and nothing more yet.
///
/// This file is deliberately thin at this stage: the Hive boxes, the session
/// gate and the navigation shell each arrive with the step that introduces
/// them, so that what runs today is only what has been written and checked.
/// What it does prove is that the project builds, Riverpod is in the tree, and
/// the compile-time API base URL arrived.
void main() {
  runApp(const ProviderScope(child: StarkVmsApp()));
}

class StarkVmsApp extends StatelessWidget {
  const StarkVmsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ShadApp(
      title: 'Stark VMS',
      themeMode: ThemeMode.system,
      theme: ShadThemeData(
        brightness: Brightness.light,
        colorScheme: const ShadSlateColorScheme.light(),
      ),
      darkTheme: ShadThemeData(
        brightness: Brightness.dark,
        colorScheme: const ShadSlateColorScheme.dark(),
      ),
      home: const _ScaffoldReadyScreen(),
    );
  }
}

class _ScaffoldReadyScreen extends StatelessWidget {
  const _ScaffoldReadyScreen();

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Scaffold(
      backgroundColor: theme.colorScheme.background,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('Stark VMS', style: theme.textTheme.h2),
            const SizedBox(height: 8),
            Text(
              'Project scaffold in place.',
              style: theme.textTheme.muted,
            ),
            const SizedBox(height: 24),
            Text('API: ${ApiConfig.baseUrl}', style: theme.textTheme.small),
          ],
        ),
      ),
    );
  }
}

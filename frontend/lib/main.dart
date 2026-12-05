import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'providers/auth_providers.dart';
import 'providers/retry_policy.dart';
import 'providers/theme_providers.dart';
import 'repositories/prefs_store.dart';
import 'repositories/session_store.dart';

/// Opens the two boxes, then starts the app.
///
/// They are opened here, before `runApp`, and handed to the providers as
/// overrides. The alternative - letting a provider open a box asynchronously -
/// would mean every reader of the session has to handle "not loaded yet", and
/// the first frame could be drawn signed out before the stored token is read.
Future<void> main() async {
  await Hive.initFlutter();
  final sessionBox = await Hive.openBox<dynamic>(SessionStore.boxName);
  final prefsBox = await Hive.openBox<dynamic>(PrefsStore.boxName);

  runApp(
    ProviderScope(
      retry: retryOnlyWhenUnanswered,
      overrides: [
        sessionBoxProvider.overrideWithValue(sessionBox),
        prefsBoxProvider.overrideWithValue(prefsBox),
      ],
      child: const StarkVmsApp(),
    ),
  );
}

class StarkVmsApp extends ConsumerWidget {
  const StarkVmsApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ShadApp(
      title: 'Stark VMS',
      themeMode: ref.watch(themeModeProvider),
      theme: ShadThemeData(
        brightness: Brightness.light,
        colorScheme: const ShadSlateColorScheme.light(),
      ),
      darkTheme: ShadThemeData(
        brightness: Brightness.dark,
        colorScheme: const ShadSlateColorScheme.dark(),
      ),
      home: const AuthGate(),
    );
  }
}

/// Decides what the app shows: the sign-in screen, the shell, or a holding
/// screen while a stored token is checked.
///
/// The screens themselves arrive with the steps that build them; until then
/// this shows what the session layer has decided, which is the part that has
/// been written and tested.
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);

    return switch (auth.status) {
      AuthStatus.checking => const _HoldingScreen(
        title: 'Restoring your session',
        detail: 'Checking the stored sign-in with the server.',
      ),
      AuthStatus.unauthenticated => _HoldingScreen(
        title: 'Signed out',
        detail: auth.sessionExpired
            ? 'Your session ended. The sign-in screen arrives with the next '
                  'step.'
            : 'The sign-in screen arrives with the next step.',
      ),
      AuthStatus.authenticated => _HoldingScreen(
        title: 'Signed in as ${auth.user?.displayName ?? 'someone'}',
        detail: 'The navigation shell arrives with a later step.',
        onSignOut: () => ref.read(authProvider.notifier).signOut(),
      ),
    };
  }
}

class _HoldingScreen extends ConsumerWidget {
  const _HoldingScreen({
    required this.title,
    required this.detail,
    this.onSignOut,
  });

  final String title;
  final String detail;
  final Future<void> Function()? onSignOut;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = ShadTheme.of(context);
    return Scaffold(
      backgroundColor: theme.colorScheme.background,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(title, style: theme.textTheme.h3),
                const SizedBox(height: 8),
                Text(
                  detail,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.muted,
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ShadButton.outline(
                      onPressed: () => ref
                          .read(themeModeProvider.notifier)
                          .toggle(theme.brightness),
                      child: Text(
                        theme.brightness == Brightness.dark
                            ? 'Light theme'
                            : 'Dark theme',
                      ),
                    ),
                    if (onSignOut != null) ...[
                      const SizedBox(width: 12),
                      ShadButton.destructive(
                        onPressed: onSignOut,
                        child: const Text('Sign out'),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

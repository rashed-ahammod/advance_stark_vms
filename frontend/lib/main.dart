import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'config/app_theme.dart';
import 'config/design.dart';
import 'config/destinations.dart';
import 'providers/auth_providers.dart';
import 'providers/file_providers.dart';
import 'providers/retry_policy.dart';
import 'providers/theme_providers.dart';
import 'repositories/platform_file_access.dart';
import 'repositories/prefs_store.dart';
import 'repositories/session_store.dart';
import 'screens/dashboard_screen.dart';
import 'screens/documents_screen.dart';
import 'screens/drivers_screen.dart';
import 'screens/login_screen.dart';
import 'screens/maintenance_screen.dart';
import 'screens/section_placeholder.dart';
import 'screens/splash_screen.dart';
import 'screens/vehicles_screen.dart';
import 'widgets/app_shell.dart';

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
        // The platform's file dialogs, overridden here and nowhere else: a
        // test hands the screens a chooser that answers from memory.
        fileAccessProvider.overrideWithValue(const PlatformFileAccess()),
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
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: const AuthGate(),
    );
  }
}

/// Decides what the app shows: the sign-in screen, the shell, or a quiet hold
/// while a stored token is checked.
///
/// All three states come from [authProvider], which owns the session; this
/// widget only picks the screen. Nothing below it has to ask whether anybody
/// is signed in, which is why no screen in the app carries a "signed out"
/// branch of its own.
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(authProvider).status;

    // Animated, and not only for show: the switch between these three is the
    // one moment the whole screen changes, and a cross-fade keeps it from
    // reading as a flash of the wrong app.
    return AnimatedSwitcher(
      duration: Motion.base,
      switchInCurve: Motion.enter,
      switchOutCurve: Motion.exit,
      child: switch (status) {
        AuthStatus.checking => const SplashScreen(),
        AuthStatus.unauthenticated => const LoginScreen(),
        AuthStatus.authenticated => AppShell(
          // The real screens replace this one section at a time; the shell
          // itself does not change when they do.
          sectionBuilder: (section) => switch (section) {
            AppSection.dashboard => const DashboardScreen(),
            AppSection.vehicles => const VehiclesScreen(),
            AppSection.drivers => const DriversScreen(),
            AppSection.documents => const DocumentsScreen(),
            AppSection.maintenance => const MaintenanceScreen(),
            // The rest arrive one step at a time; the shell does not change
            // when they do.
            _ => SectionPlaceholder(section: section),
          },
        ),
      },
    );
  }
}

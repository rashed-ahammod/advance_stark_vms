import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:stark_vms_app/config/app_theme.dart';
import 'package:stark_vms_app/config/destinations.dart';
import 'package:stark_vms_app/providers/auth_providers.dart';
import 'package:stark_vms_app/providers/navigation_providers.dart';
import 'package:stark_vms_app/providers/theme_providers.dart';
import 'package:stark_vms_app/repositories/prefs_store.dart';
import 'package:stark_vms_app/repositories/session_store.dart';
import 'package:stark_vms_app/widgets/app_shell.dart';

import '../hive_fixture.dart';

void main() {
  late HiveFixture hive;
  late Box<dynamic> sessionBox;
  late Box<dynamic> prefsBox;

  setUp(() async {
    // Static, so it has to be cleared: otherwise each test counts the
    // previous ones' sections too.
    _CountingSectionState.builds.clear();
    hive = await HiveFixture.create();
    sessionBox = await hive.open(SessionStore.boxName);
    prefsBox = await hive.open(PrefsStore.boxName);
  });

  tearDown(() async {
    await hive.dispose();
    // The window size is global to the test binding, so a test that changed it
    // has to put it back or it leaks into the next one.
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.resetPhysicalSize();
    view.resetDevicePixelRatio();
  });

  /// The shell at a given window size, with stand-in section screens.
  ///
  /// The sections are stand-ins on purpose: the shell's job is the frame, and
  /// a test that mounted the real screens would be testing them instead - and
  /// would need a server.
  Future<void> pumpShell(WidgetTester tester, Size size) async {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = size;
    view.devicePixelRatio = 1;
    addTearDown(view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionBoxProvider.overrideWithValue(sessionBox),
          prefsBoxProvider.overrideWithValue(prefsBox),
        ],
        child: ShadApp(
          theme: AppTheme.light(),
          home: AppShell(
            sectionBuilder: (section) => _CountingSection(section: section),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  group('the shell takes its shape from the window, not the device', () {
    testWidgets('a wide window gets a rail with the names written out', (
      tester,
    ) async {
      await pumpShell(tester, const Size(1400, 900));

      expect(find.byType(NavRail), findsOneWidget);
      expect(find.byType(BottomBar), findsNothing);
      // Every section named, including the ones a phone hides behind a sheet.
      for (final section in AppSection.values) {
        expect(find.text(section.title), findsWidgets);
      }
    });

    testWidgets('a medium window keeps the rail but drops the labels', (
      tester,
    ) async {
      await pumpShell(tester, const Size(900, 700));

      expect(find.byType(NavRail), findsOneWidget);
      expect(find.byType(BottomBar), findsNothing);
      // Icons only; the names come back as tooltips.
      expect(find.text('Maintenance'), findsNothing);
      expect(find.byType(ShadTooltip), findsNWidgets(AppSection.values.length));
    });

    testWidgets('a phone-width window gets the bottom bar', (tester) async {
      await pumpShell(tester, const Size(390, 820));

      expect(find.byType(NavRail), findsNothing);
      expect(find.byType(BottomBar), findsOneWidget);
      expect(find.byType(CompactTopBar), findsOneWidget);

      // Three sections in the bar, plus the way to the rest.
      for (final section in AppSection.primary) {
        expect(find.text(section.shortTitle), findsOneWidget);
      }
      expect(find.text('More'), findsOneWidget);
      expect(find.text(AppSection.maintenance.shortTitle), findsNothing);
    });
  });

  group('moving between sections', () {
    testWidgets('a rail item opens its section', (tester) async {
      await pumpShell(tester, const Size(1400, 900));

      expect(find.text('showing dashboard'), findsOneWidget);

      await tester.tap(find.text('Drivers'));
      await tester.pumpAndSettle();

      expect(find.text('showing drivers'), findsOneWidget);
    });

    testWidgets('a section keeps its state while another is on screen', (
      tester,
    ) async {
      await pumpShell(tester, const Size(1400, 900));

      expect(_CountingSectionState.builds[AppSection.dashboard], 1);

      await tester.tap(find.text('Vehicles'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dashboard'));
      await tester.pumpAndSettle();

      // Built once, not three times: the dashboard was kept alive, so coming
      // back to it does not re-fetch the fleet or lose the scroll position.
      expect(_CountingSectionState.builds[AppSection.dashboard], 1);
      expect(_CountingSectionState.builds[AppSection.vehicles], 1);
    });

    testWidgets('the overflow sheet reaches every section', (tester) async {
      await pumpShell(tester, const Size(390, 820));

      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();

      for (final section in AppSection.values) {
        expect(find.text(section.title), findsWidgets);
      }

      await tester.tap(find.text('Maintenance'));
      await tester.pumpAndSettle();

      expect(find.text('showing maintenance'), findsOneWidget);
      // The bar now names the section it is showing rather than claiming
      // nothing is selected.
      expect(find.text('More'), findsNothing);
      expect(find.text(AppSection.maintenance.shortTitle), findsOneWidget);
    });

    testWidgets('a section already on screen is not re-reported', (
      tester,
    ) async {
      await pumpShell(tester, const Size(1400, 900));
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AppShell)),
      );
      var changes = 0;
      container.listen(sectionProvider, (_, _) => changes++);

      await tester.tap(find.text('Dashboard'));
      await tester.pumpAndSettle();

      expect(changes, 0);
    });
  });

  group('the account controls', () {
    testWidgets('the rail offers the theme the press leads to', (tester) async {
      await pumpShell(tester, const Size(1400, 900));

      // Light theme, so the button offers dark.
      expect(find.text('Dark'), findsOneWidget);
      expect(find.text('Sign out'), findsOneWidget);
    });

    testWidgets('a phone keeps those controls in the top bar', (tester) async {
      await pumpShell(tester, const Size(390, 820));

      // Icons only up there - there is no room for words - but both are
      // present, so nothing is unreachable on a phone.
      expect(
        find.descendant(
          of: find.byType(CompactTopBar),
          matching: find.byType(ShadButton),
        ),
        findsNWidgets(2),
      );
    });

    testWidgets('signing out is wired to the session, not to the shell', (
      tester,
    ) async {
      await pumpShell(tester, const Size(1400, 900));
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AppShell)),
      );

      await tester.runAsync(() async {
        await tester.tap(find.text('Sign out'));
        await tester.pump();
      });

      expect(container.read(authProvider).status, AuthStatus.unauthenticated);
      expect(container.read(sessionStoreProvider).token, isNull);
    });
  });

  group('the theme toggle', () {
    testWidgets('writes the choice where it will be found again', (
      tester,
    ) async {
      await pumpShell(tester, const Size(1400, 900));
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AppShell)),
      );

      await tester.runAsync(() async {
        await tester.tap(find.text('Dark'));
        await tester.pump();
      });

      expect(container.read(themeModeProvider), ThemeMode.dark);
      expect(prefsBox.get('theme_mode'), 'dark');
    });
  });
}

/// A stand-in section that says which one it is and counts how often it is
/// created from scratch.
class _CountingSection extends StatefulWidget {
  const _CountingSection({required this.section});

  final AppSection section;

  @override
  State<_CountingSection> createState() => _CountingSectionState();
}

class _CountingSectionState extends State<_CountingSection> {
  static final Map<AppSection, int> builds = {};

  @override
  void initState() {
    super.initState();
    builds[widget.section] = (builds[widget.section] ?? 0) + 1;
  }

  @override
  Widget build(BuildContext context) {
    return Center(child: Text('showing ${widget.section.name}'));
  }
}

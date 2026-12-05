import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:stark_vms_app/config/app_theme.dart';
import 'package:stark_vms_app/network/dio_client.dart';
import 'package:stark_vms_app/providers/api_providers.dart';
import 'package:stark_vms_app/providers/auth_providers.dart';
import 'package:stark_vms_app/providers/export_providers.dart';
import 'package:stark_vms_app/providers/retry_policy.dart';
import 'package:stark_vms_app/providers/theme_providers.dart';
import 'package:stark_vms_app/repositories/prefs_store.dart';
import 'package:stark_vms_app/repositories/session_store.dart';
import 'package:stark_vms_app/screens/assignments_screen.dart';
import 'package:stark_vms_app/screens/documents_screen.dart';
import 'package:stark_vms_app/screens/drivers_screen.dart';
import 'package:stark_vms_app/screens/maintenance_screen.dart';
import 'package:stark_vms_app/screens/vehicles_screen.dart';
import 'package:stark_vms_app/widgets/export_button.dart';

import '../hive_fixture.dart';
import '../network/recording_adapter.dart';

const _metaBody = '''
{
  "enums": {
    "vehicleType": ["CAR"], "fuelType": ["PETROL"],
    "vehicleStatus": ["AVAILABLE"], "driverStatus": ["ACTIVE"],
    "documentType": ["INSURANCE"], "maintenanceType": ["OIL_CHANGE"],
    "expiryStatus": ["VALID"], "alertType": ["DOCUMENT_EXPIRED"],
    "alertSeverity": ["CRITICAL"]
  },
  "vehicleStatusTransitions": {"AVAILABLE": ["IN_USE"]},
  "lists": {
    "vehicles": {"sortableFields":["id"],"defaultSortBy":"id","defaultSortDir":"desc"},
    "drivers": {"sortableFields":["id"],"defaultSortBy":"id","defaultSortDir":"desc"},
    "documents": {"sortableFields":["expiryDate"],"defaultSortBy":"expiryDate","defaultSortDir":"asc"},
    "maintenance": {"sortableFields":["serviceDate"],"defaultSortBy":"serviceDate","defaultSortDir":"desc"},
    "assignments": {"sortableFields":["assignedAt"],"defaultSortBy":"assignedAt","defaultSortDir":"desc"}
  },
  "limits": {
    "maxPageSize": 100, "defaultPageSize": 20,
    "maxDocumentSizeBytes": 5242880, "maxDocumentSize": "5 MB",
    "allowedDocumentContentTypes": ["application/pdf"],
    "maxPhotoSizeBytes": 2097152, "maxPhotoSize": "2 MB",
    "allowedPhotoContentTypes": ["image/jpeg"],
    "maxExportRows": 10000, "documentExpiryWarningDays": 30
  }
}
''';

const _emptyPage = '{"content":[],"hasNext":false,"totalElements":0}';

void main() {
  late HiveFixture hive;
  late Box<dynamic> sessionBox;
  late Box<dynamic> prefsBox;

  setUp(() async {
    hive = await HiveFixture.create();
    sessionBox = await hive.open(SessionStore.boxName);
    prefsBox = await hive.open(PrefsStore.boxName);
  });

  tearDown(() async {
    await hive.dispose();
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.resetPhysicalSize();
    view.resetDevicePixelRatio();
  });

  Future<void> pumpScreen(WidgetTester tester, Widget screen) async {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(1400, 1000);
    view.devicePixelRatio = 1;

    final adapter = RecordingAdapter((options) {
      if (options.path.contains('/meta')) {
        return jsonResponse(_metaBody);
      }
      return jsonResponse(_emptyPage);
    });

    await tester.pumpWidget(
      ProviderScope(
        retry: retryOnlyWhenUnanswered,
        overrides: [
          sessionBoxProvider.overrideWithValue(sessionBox),
          prefsBoxProvider.overrideWithValue(prefsBox),
          dioProvider.overrideWith((ref) {
            final dio = createDioClient(
              readToken: () => ref.read(sessionStoreProvider).token,
              onUnauthorized: () => ref.read(sessionStoreProvider).clear(),
            );
            dio.httpClientAdapter = adapter;
            return dio;
          }),
        ],
        child: ShadApp(theme: AppTheme.light(), home: screen),
      ),
    );
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 120));
    });
    await tester.pump();
    await tester.pumpAndSettle(const Duration(milliseconds: 20));
  }

  /// Each list exports itself, and exports the right thing: a screen wired to
  /// another list's kind would download a spreadsheet of the wrong rows, which
  /// is exactly the mistake a reader would not notice.
  const wiring = <(String, ExportKind)>[
    ('vehicles', ExportKind.vehicles),
    ('drivers', ExportKind.drivers),
    ('documents', ExportKind.documents),
    ('maintenance', ExportKind.maintenance),
    ('assignments', ExportKind.assignments),
  ];

  Widget screenFor(String name) => switch (name) {
    'vehicles' => const VehiclesScreen(),
    'drivers' => const DriversScreen(),
    'documents' => const DocumentsScreen(),
    'maintenance' => const MaintenanceScreen(),
    _ => const AssignmentsScreen(),
  };

  for (final (name, kind) in wiring) {
    testWidgets('the $name list offers its own export', (tester) async {
      await pumpScreen(tester, screenFor(name));

      final buttons = tester
          .widgetList<ExportButton>(find.byType(ExportButton))
          .toList();
      expect(buttons, hasLength(1));
      expect(buttons.single.kind, kind);
      expect(find.text('Export'), findsOneWidget);
    });
  }

  testWidgets('the export sits beside the add button, not instead of it', (
    tester,
  ) async {
    await pumpScreen(tester, const VehiclesScreen());

    // Reading, not writing: an export must not crowd out the thing the page
    // is actually for.
    // Twice, because this list is empty and its empty state offers it too.
    expect(find.text('Add vehicle'), findsNWidgets(2));
    expect(find.text('Export'), findsOneWidget);
  });

  testWidgets('both actions fit a phone, wrapped under the heading', (
    tester,
  ) async {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(390, 844);
    view.devicePixelRatio = 1;

    await pumpScreen(tester, const AssignmentsScreen());

    expect(tester.takeException(), isNull);
    expect(find.text('Export'), findsOneWidget);
    expect(find.text('Hand over a vehicle'), findsNWidgets(2));
  });
}

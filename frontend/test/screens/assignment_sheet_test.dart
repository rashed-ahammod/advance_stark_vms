import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:stark_vms_app/config/app_theme.dart';
import 'package:stark_vms_app/models/driver_assignment.dart';
import 'package:stark_vms_app/network/dio_client.dart';
import 'package:stark_vms_app/providers/api_providers.dart';
import 'package:stark_vms_app/providers/auth_providers.dart';
import 'package:stark_vms_app/providers/retry_policy.dart';
import 'package:stark_vms_app/providers/theme_providers.dart';
import 'package:stark_vms_app/repositories/prefs_store.dart';
import 'package:stark_vms_app/repositories/session_store.dart';
import 'package:stark_vms_app/screens/assignment_sheet.dart';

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

const _listJson = '{"content":[],"hasNext":false,"totalElements":0}';

const _vehicleJson = '''
{
  "id": 4, "vehicleNumber": "DHAKA-GA-4", "vehicleType": "TRUCK",
  "brand": "Tata", "model": "LPT", "status": "AVAILABLE"
}''';

DriverAssignment spell({
  int? driverId = 7,
  String driverName = 'Rahim Uddin',
  DateTime? releasedAt,
  int days = 20,
}) {
  return DriverAssignment(
    id: 31,
    vehicleId: 4,
    vehicleNumber: 'DHAKA-GA-4',
    driverId: driverId,
    driverName: driverName,
    assignedAt: DateTime(2026, 11, 1, 9),
    releasedAt: releasedAt,
    active: releasedAt == null,
    days: days,
  );
}

void main() {
  late HiveFixture hive;
  late Box<dynamic> sessionBox;
  late Box<dynamic> prefsBox;
  late RecordingAdapter adapter;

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

  Future<void> pumpSheet(
    WidgetTester tester,
    DriverAssignment subject, {
    ResponseBody Function(RequestOptions)? responder,
    Size size = const Size(1400, 1000),
  }) async {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = size;
    view.devicePixelRatio = 1;

    adapter = RecordingAdapter((options) {
      if (options.path.contains('/meta')) {
        return jsonResponse(_metaBody);
      }
      return (responder ?? (_) => jsonResponse(_listJson))(options);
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
        child: ShadApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Center(
              child: ShadButton(
                onPressed: () => showAssignment(context, spell: subject),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 120));
    });
    await tester.pump();
    await tester.pumpAndSettle();
  }

  List<RequestOptions> writes() => [
    for (final request in adapter.requests)
      if (request.method != 'GET') request,
  ];

  group('one spell, read out', () {
    testWidgets('names the driver, the vehicle and the two moments', (
      tester,
    ) async {
      await pumpSheet(tester, spell(releasedAt: DateTime(2026, 11, 21, 17)));
      await settle(tester);

      // Twice each: the sheet's heading, and the line that leads through to
      // them.
      expect(find.text('Rahim Uddin'), findsNWidgets(2));
      expect(find.text('DHAKA-GA-4'), findsNWidgets(2));
      expect(find.text('1 November 2026'), findsOneWidget);
      expect(find.text('21 November 2026'), findsOneWidget);
      expect(find.text('20 days'), findsOneWidget);
    });

    testWidgets('an open spell is given no release date and no invented one', (
      tester,
    ) async {
      await pumpSheet(tester, spell(days: 12));
      await settle(tester);

      expect(find.text('Driving now'), findsOneWidget);
      expect(find.text('Held so far'), findsOneWidget);
      expect(find.text('12 days'), findsOneWidget);
      // Not "today": the server has recorded no release.
      expect(find.text('Handed back'), findsOneWidget);
      expect(find.text('-'), findsOneWidget);
    });

    testWidgets('a finished spell counts the days in the past tense', (
      tester,
    ) async {
      await pumpSheet(tester, spell(releasedAt: DateTime(2026, 11, 21, 17)));
      await settle(tester);

      expect(find.text('Held for'), findsOneWidget);
      expect(find.text('Held so far'), findsNothing);
    });

    testWidgets('nothing on it edits the spell', (tester) async {
      await pumpSheet(tester, spell(releasedAt: DateTime(2026, 11, 21, 17)));
      await settle(tester);

      // The backend has no endpoint that rewrites a spell, so there is no
      // correction here and no delete.
      expect(find.text('Correct the details'), findsNothing);
      expect(find.text('Delete spell'), findsNothing);
      expect(
        find.textContaining('cannot be edited'),
        findsOneWidget,
      );
    });

    testWidgets('a spell whose driver has gone says so, and offers no way '
        'through to them', (tester) async {
      await pumpSheet(
        tester,
        spell(driverId: null, driverName: 'Karim Mia'),
      );
      await settle(tester);

      // Only the heading: with the driver gone there is no line through to
      // them to repeat it.
      expect(find.text('Karim Mia'), findsOneWidget);
      expect(
        find.textContaining('driver record has since been deleted'),
        findsOneWidget,
      );
      // The vehicle is still reachable; the driver is not.
      expect(find.text('DHAKA-GA-4'), findsNWidgets(2));
    });

    testWidgets('a driver still on file is reachable from the spell', (
      tester,
    ) async {
      await pumpSheet(tester, spell(releasedAt: DateTime(2026, 11, 21, 17)));
      await settle(tester);

      expect(
        find.text('The driver, their licence and their other spells'),
        findsOneWidget,
      );
    });

    testWidgets('the sheet fits a phone', (tester) async {
      await pumpSheet(tester, spell(), size: const Size(390, 844));
      await settle(tester);

      expect(tester.takeException(), isNull);
      expect(find.text('Driving now'), findsOneWidget);
    });
  });

  group('ending a spell', () {
    testWidgets('a finished spell is not offered a release', (tester) async {
      await pumpSheet(tester, spell(releasedAt: DateTime(2026, 11, 21, 17)));
      await settle(tester);

      // There is nothing to close: the backend closes the vehicle's *open*
      // spell, and this one is not it.
      expect(find.text('Take the vehicle back'), findsNothing);
    });

    testWidgets('an open spell is, and it asks before acting', (tester) async {
      await pumpSheet(tester, spell());
      await settle(tester);

      await tester.tap(find.text('Take the vehicle back'));
      await tester.pumpAndSettle();

      expect(find.text('Take DHAKA-GA-4 back?'), findsOneWidget);
      expect(find.textContaining('stays in the history'), findsOneWidget);

      await tester.tap(find.text('Leave it with them'));
      await settle(tester);

      expect(writes(), isEmpty);
    });

    testWidgets('confirming goes through the vehicle, not the history', (
      tester,
    ) async {
      await pumpSheet(
        tester,
        spell(),
        responder: (options) => options.method == 'DELETE'
            ? jsonResponse(_vehicleJson)
            : jsonResponse(_listJson),
      );
      await settle(tester);

      await tester.tap(find.text('Take the vehicle back'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Take it back'));
      await settle(tester);

      final write = writes().single;
      expect(write.method, 'DELETE');
      expect(write.path, '/vehicles/4/driver');
    });

    testWidgets('a refusal is shown in the server\'s words and the sheet '
        'stays', (tester) async {
      await pumpSheet(
        tester,
        spell(),
        responder: (options) => options.method == 'DELETE'
            ? jsonResponse(
                '{"status":404,"error":"Not Found",'
                '"message":"Vehicle 4 was not found"}',
                statusCode: 404,
              )
            : jsonResponse(_listJson),
      );
      await settle(tester);

      await tester.tap(find.text('Take the vehicle back'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Take it back'));
      await settle(tester);

      expect(
        find.textContaining('Vehicle 4 was not found'),
        findsOneWidget,
      );
      expect(find.text('Take the vehicle back'), findsOneWidget);
    });
  });
}

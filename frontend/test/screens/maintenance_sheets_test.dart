import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:stark_vms_app/config/app_theme.dart';
import 'package:stark_vms_app/models/maintenance_record.dart';
import 'package:stark_vms_app/network/dio_client.dart';
import 'package:stark_vms_app/providers/api_providers.dart';
import 'package:stark_vms_app/providers/auth_providers.dart';
import 'package:stark_vms_app/providers/retry_policy.dart';
import 'package:stark_vms_app/providers/theme_providers.dart';
import 'package:stark_vms_app/repositories/prefs_store.dart';
import 'package:stark_vms_app/repositories/session_store.dart';
import 'package:stark_vms_app/screens/maintenance_actions_sheet.dart';
import 'package:stark_vms_app/screens/maintenance_form_sheet.dart';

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

final _record = MaintenanceRecord(
  id: 31,
  vehicleId: 4,
  vehicleNumber: 'DHAKA-GA-11-1234',
  serviceDate: DateTime(2026, 11, 20),
  maintenanceType: MaintenanceType.oilChange,
  cost: 4500,
  workshopName: 'Rahman Motors',
  workshopContact: '01710000000',
  odometerReading: 84000,
  nextServiceDate: DateTime(2027, 2, 20),
  notes: 'Filter replaced as well.',
);

const _recordJson = '''
{
  "id": 31, "vehicleId": 4, "vehicleNumber": "DHAKA-GA-11-1234",
  "serviceDate": "2026-11-20", "maintenanceType": "OIL_CHANGE",
  "cost": 4500, "workshopName": "Rahman Motors",
  "workshopContact": "01710000000", "odometerReading": 84000,
  "nextServiceDate": "2027-02-20", "notes": null,
  "createdAt": "2026-11-20T09:00:00", "updatedAt": "2026-11-20T09:00:00"
}''';

const _listJson = '{"content":[],"hasNext":false,"totalElements":0}';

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

  Future<void> pumpOpener(
    WidgetTester tester, {
    required Future<void> Function(BuildContext context) open,
    required ResponseBody Function(RequestOptions) responder,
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
      return responder(options);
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
                onPressed: () => open(context),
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

  group('recording a service', () {
    testWidgets('asks for the two fields the backend requires, and says the '
        'rest may be left', (tester) async {
      await pumpOpener(
        tester,
        open: (context) =>
            showMaintenanceForm(context, vehicleId: 4, vehicleNumber: 'DH-1'),
        responder: (_) => jsonResponse(_listJson),
      );
      await settle(tester);

      expect(find.text('Record a service'), findsOneWidget);
      expect(find.text('Kind of work'), findsOneWidget);
      expect(find.text('Serviced on'), findsOneWidget);
      expect(
        find.textContaining('kind of work are required'),
        findsOneWidget,
      );
      // Everything else is optional on the server too.
      expect(find.text('Optional'), findsNWidgets(5));
    });

    testWidgets('names no currency, because the backend names none', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        open: (context) => showMaintenanceForm(context, vehicleId: 4),
        responder: (_) => jsonResponse(_listJson),
      );
      await settle(tester);

      expect(find.text('Cost'), findsOneWidget);
      expect(find.textContaining('৳'), findsNothing);
      expect(find.textContaining('BDT'), findsNothing);
      expect(find.textContaining(r'$'), findsNothing);
    });

    testWidgets('explains that a low reading does not rewind the vehicle', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        open: (context) => showMaintenanceForm(context, vehicleId: 4),
        responder: (_) => jsonResponse(_listJson),
      );
      await settle(tester);

      expect(
        find.textContaining('kept on this service only'),
        findsOneWidget,
      );
    });

    testWidgets('sends what was typed to the vehicle it belongs to', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        open: (context) => showMaintenanceForm(context, vehicleId: 4),
        responder: (options) => options.method == 'POST'
            ? jsonResponse(_recordJson, statusCode: 201)
            : jsonResponse(_listJson),
      );
      await settle(tester);

      await tester.enterText(find.byType(ShadInput).at(0), '4500');
      await tester.enterText(find.byType(ShadInput).at(1), '84000');
      await tester.enterText(find.byType(ShadInput).at(2), 'Rahman Motors');
      await tester.pump();
      await tester.tap(find.text('Record service'));
      await settle(tester);

      final write = writes().single;
      expect(write.path, '/vehicles/4/maintenance');
      final body = write.data as Map<String, dynamic>;
      expect(body['cost'], 4500);
      expect(body['odometerReading'], 84000);
      expect(body['workshopName'], 'Rahman Motors');
      expect(body['maintenanceType'], 'ROUTINE_SERVICE');
      // The vehicle is in the path, so the body does not repeat it.
      expect(body.containsKey('vehicleId'), isFalse);
    });

    testWidgets('a cost that is not a number is caught before the request', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        open: (context) => showMaintenanceForm(context, vehicleId: 4),
        responder: (_) => jsonResponse(_listJson),
      );
      await settle(tester);

      await tester.enterText(find.byType(ShadInput).at(0), 'about 4500');
      await tester.pump();
      await tester.tap(find.text('Record service'));
      await settle(tester);

      expect(find.text('Enter a number, or leave it empty'), findsOneWidget);
      expect(writes(), isEmpty);
    });

    testWidgets('a negative reading is refused here too', (tester) async {
      await pumpOpener(
        tester,
        open: (context) => showMaintenanceForm(context, vehicleId: 4),
        responder: (_) => jsonResponse(_listJson),
      );
      await settle(tester);

      await tester.enterText(find.byType(ShadInput).at(1), '-20');
      await tester.pump();
      await tester.tap(find.text('Record service'));
      await settle(tester);

      expect(find.text('A reading cannot be negative'), findsOneWidget);
      expect(writes(), isEmpty);
    });

    testWidgets("the server's per-field answers land on the fields", (
      tester,
    ) async {
      await pumpOpener(
        tester,
        open: (context) => showMaintenanceForm(context, vehicleId: 4),
        responder: (options) => options.method == 'POST'
            ? jsonResponse(
                '{"status":400,"error":"Bad Request",'
                '"message":"Validation failed",'
                '"errors":{"serviceDate":"A service date is required"}}',
                statusCode: 400,
              )
            : jsonResponse(_listJson),
      );
      await settle(tester);

      await tester.tap(find.text('Record service'));
      await settle(tester);

      expect(find.text('A service date is required'), findsOneWidget);
      // The sheet stays open so the answer can be acted on.
      expect(find.text('Record a service'), findsOneWidget);
    });

    testWidgets('an answer that names no field is said above the form', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        open: (context) => showMaintenanceForm(context, vehicleId: 4),
        responder: (options) => options.method == 'POST'
            ? jsonResponse(
                '{"status":404,"error":"Not Found",'
                '"message":"Vehicle 4 was not found"}',
                statusCode: 404,
              )
            : jsonResponse(_listJson),
      );
      await settle(tester);

      await tester.tap(find.text('Record service'));
      await settle(tester);

      expect(find.text('Vehicle 4 was not found'), findsOneWidget);
    });

    testWidgets('the form fits a phone', (tester) async {
      await pumpOpener(
        tester,
        open: (context) => showMaintenanceForm(context, vehicleId: 4),
        responder: (_) => jsonResponse(_listJson),
        size: const Size(390, 844),
      );
      await settle(tester);

      expect(tester.takeException(), isNull);
      expect(find.text('Record a service'), findsOneWidget);
    });
  });

  group('correcting a service', () {
    testWidgets('opens on what is on file', (tester) async {
      await pumpOpener(
        tester,
        open: (context) =>
            showMaintenanceForm(context, vehicleId: 4, record: _record),
        responder: (_) => jsonResponse(_listJson),
      );
      await settle(tester);

      expect(find.text('Correct the oil change'), findsOneWidget);
      expect(find.text('4500'), findsOneWidget);
      expect(find.text('84000'), findsOneWidget);
      expect(find.text('Rahman Motors'), findsOneWidget);
      expect(find.text('Filter replaced as well.'), findsOneWidget);
      expect(find.text('20 Nov 2026'), findsOneWidget);
      expect(find.text('20 Feb 2027'), findsOneWidget);
    });

    testWidgets('a cost of nothing reads as empty, not as zero', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        open: (context) => showMaintenanceForm(
          context,
          vehicleId: 4,
          record: MaintenanceRecord(
            id: 31,
            vehicleId: 4,
            serviceDate: DateTime(2026, 11, 20),
            maintenanceType: MaintenanceType.inspection,
          ),
        ),
        responder: (_) => jsonResponse(_listJson),
      );
      await settle(tester);

      expect(find.text('0'), findsNothing);
    });

    testWidgets('says the vehicle cannot be changed here', (tester) async {
      await pumpOpener(
        tester,
        open: (context) =>
            showMaintenanceForm(context, vehicleId: 4, record: _record),
        responder: (_) => jsonResponse(_listJson),
      );
      await settle(tester);

      // There is no endpoint that moves a service to another vehicle.
      expect(
        find.textContaining('cannot be changed here'),
        findsOneWidget,
      );
    });

    testWidgets('saves the whole record, not only what was touched', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        open: (context) =>
            showMaintenanceForm(context, vehicleId: 4, record: _record),
        responder: (options) => options.method == 'PUT'
            ? jsonResponse(_recordJson)
            : jsonResponse(_listJson),
      );
      await settle(tester);

      await tester.enterText(find.byType(ShadInput).at(2), 'Karim Motors');
      await tester.pump();
      await tester.tap(find.text('Save changes'));
      await settle(tester);

      final write = writes().firstWhere((r) => r.method == 'PUT');
      expect(write.path, '/vehicles/4/maintenance/31');
      final body = write.data as Map<String, dynamic>;
      expect(body['workshopName'], 'Karim Motors');
      expect(body['cost'], 4500);
      expect(body['odometerReading'], 84000);
      expect(body['nextServiceDate'], '2027-02-20');
    });
  });

  group('one service, read out', () {
    testWidgets('shows what the row had no room for', (tester) async {
      await pumpOpener(
        tester,
        open: (context) => showMaintenanceActions(context, record: _record),
        responder: (_) => jsonResponse(_listJson),
      );
      await settle(tester);

      expect(find.text('Oil change'), findsOneWidget);
      expect(find.text('01710000000'), findsOneWidget);
      expect(find.text('Filter replaced as well.'), findsOneWidget);
      expect(find.text('84,000 km'), findsOneWidget);
    });

    testWidgets('a plan is said to hold only while this is the newest '
        'service', (tester) async {
      await pumpOpener(
        tester,
        open: (context) => showMaintenanceActions(context, record: _record),
        responder: (_) => jsonResponse(_listJson),
      );
      await settle(tester);

      expect(find.textContaining('Planned for 20 Feb 2027'), findsOneWidget);
      expect(find.textContaining("vehicle's newest"), findsOneWidget);
    });

    testWidgets('no plan is said plainly, not left blank', (tester) async {
      await pumpOpener(
        tester,
        open: (context) => showMaintenanceActions(
          context,
          record: MaintenanceRecord(
            id: 31,
            vehicleId: 4,
            serviceDate: DateTime(2026, 11, 20),
            maintenanceType: MaintenanceType.inspection,
          ),
        ),
        responder: (_) => jsonResponse(_listJson),
      );
      await settle(tester);

      expect(
        find.text('No next service was planned at this one.'),
        findsOneWidget,
      );
    });

    testWidgets('offers no status to move between, because a service has '
        'none', (tester) async {
      await pumpOpener(
        tester,
        open: (context) => showMaintenanceActions(context, record: _record),
        responder: (_) => jsonResponse(_listJson),
      );
      await settle(tester);

      expect(find.text('Set status to'), findsNothing);
      expect(find.text('Correct the details'), findsOneWidget);
      expect(find.text('Delete service'), findsOneWidget);
    });

    testWidgets('deleting asks first, and says the odometer stays', (
      tester,
    ) async {
      await pumpOpener(
        tester,
        open: (context) => showMaintenanceActions(context, record: _record),
        responder: (_) => jsonResponse(_listJson),
      );
      await settle(tester);

      await tester.tap(find.text('Delete service'));
      await tester.pumpAndSettle();

      expect(find.text('Delete this oil change?'), findsOneWidget);
      expect(find.textContaining('never winds one back'), findsOneWidget);

      await tester.tap(find.text('Keep it'));
      await settle(tester);

      expect(writes(), isEmpty);
    });

    testWidgets('confirming deletes the one record', (tester) async {
      await pumpOpener(
        tester,
        open: (context) => showMaintenanceActions(context, record: _record),
        responder: (options) => options.method == 'DELETE'
            ? jsonResponse('', statusCode: 204)
            : jsonResponse(_listJson),
      );
      await settle(tester);

      await tester.tap(find.text('Delete service'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete service').last);
      await settle(tester);

      final write = writes().single;
      expect(write.method, 'DELETE');
      expect(write.path, '/vehicles/4/maintenance/31');
    });

    testWidgets('a refused delete is said in the server\'s words, and the '
        'record stays', (tester) async {
      await pumpOpener(
        tester,
        open: (context) => showMaintenanceActions(context, record: _record),
        responder: (options) => options.method == 'DELETE'
            ? jsonResponse(
                '{"status":404,"error":"Not Found",'
                '"message":"Maintenance record 31 was not found"}',
                statusCode: 404,
              )
            : jsonResponse(_listJson),
      );
      await settle(tester);

      await tester.tap(find.text('Delete service'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete service').last);
      await settle(tester);

      expect(
        find.textContaining('Maintenance record 31 was not found'),
        findsOneWidget,
      );
      expect(find.text('Oil change'), findsOneWidget);
    });

    testWidgets('the sheet fits a phone', (tester) async {
      await pumpOpener(
        tester,
        open: (context) => showMaintenanceActions(context, record: _record),
        responder: (_) => jsonResponse(_listJson),
        size: const Size(390, 844),
      );
      await settle(tester);

      expect(tester.takeException(), isNull);
      expect(find.text('Oil change'), findsOneWidget);
    });
  });
}

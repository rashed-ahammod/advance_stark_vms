import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:stark_vms_app/config/app_theme.dart';
import 'package:stark_vms_app/network/dio_client.dart';
import 'package:stark_vms_app/providers/api_providers.dart';
import 'package:stark_vms_app/providers/auth_providers.dart';
import 'package:stark_vms_app/providers/retry_policy.dart';
import 'package:stark_vms_app/providers/theme_providers.dart';
import 'package:stark_vms_app/providers/vehicle_overview_providers.dart';
import 'package:stark_vms_app/repositories/prefs_store.dart';
import 'package:stark_vms_app/repositories/session_store.dart';
import 'package:stark_vms_app/screens/vehicle_overview_screen.dart';
import 'package:stark_vms_app/widgets/alert_row.dart';
import 'package:stark_vms_app/widgets/error_view.dart';
import 'package:stark_vms_app/widgets/loading_skeletons.dart';
import 'package:stark_vms_app/widgets/vehicle_photo.dart';

import '../hive_fixture.dart';
import '../network/recording_adapter.dart';

/// An overview shaped exactly like the backend's, so the screen is tested
/// against the response it will actually get.
String overviewJson({
  String status = 'AVAILABLE',
  bool hasPhoto = false,
  String? photoUpdatedAt,
  bool withDriver = false,
  String? vehicleContact,
  int documentTotal = 4,
  int expired = 1,
  int expiringSoon = 1,
  int valid = 1,
  int noExpiry = 1,
  int archived = 2,
  String? nextToExpire = 'INSURANCE',
  String nextExpiryStatus = 'EXPIRED',
  int nextDays = -6,
  int serviceCount = 3,
  double? totalCost = 48250.5,
  bool withLastService = true,
  String? nextServiceDate = '2027-01-10',
  int? daysUntilNextService = 36,
  int assignmentTotal = 2,
  bool withCurrentSpell = false,
  List<String> alerts = const [],
}) {
  const vehicleId = 4;
  const driver = '''
{
  "id": 7, "fullName": "Rahim Uddin", "phone": "01710000000",
  "licenceNumber": "DL-77-1234", "licenceExpiryDate": "2027-06-30",
  "licenceExpiryStatus": "VALID", "daysUntilLicenceExpiry": 207,
  "nationalId": null, "dateOfBirth": null, "email": null, "address": null,
  "joiningDate": "2024-01-10", "hasPhoto": false, "photoUpdatedAt": null,
  "status": "ACTIVE", "createdAt": null, "updatedAt": null
}''';

  final nextPaper = nextToExpire == null
      ? 'null'
      : '''
{
  "id": 11, "vehicleId": $vehicleId, "vehicleNumber": "DHAKA-GA-11-1234",
  "documentType": "$nextToExpire", "documentNumber": "INS-900",
  "issueDate": "2026-01-01", "expiryDate": "2026-11-29",
  "expiryStatus": "$nextExpiryStatus", "daysUntilExpiry": $nextDays,
  "fileName": null, "contentType": null, "fileSize": null, "notes": null,
  "archived": false, "supersededById": null,
  "uploadedAt": null, "updatedAt": null
}''';

  final lastService = withLastService
      ? '''
{
  "id": 21, "vehicleId": $vehicleId, "vehicleNumber": "DHAKA-GA-11-1234",
  "serviceDate": "2026-10-12", "maintenanceType": "OIL_CHANGE",
  "cost": 4200, "workshopName": "Mirpur Auto", "workshopContact": null,
  "odometerReading": 81500, "nextServiceDate": "2027-01-10", "notes": null,
  "createdAt": null, "updatedAt": null
}'''
      : 'null';

  final spell = withCurrentSpell
      ? '''
{
  "id": 31, "vehicleId": $vehicleId, "vehicleNumber": "DHAKA-GA-11-1234",
  "driverId": 7, "driverName": "Rahim Uddin",
  "assignedAt": "2026-11-20T09:00:00", "releasedAt": null,
  "active": true, "days": 15
}'''
      : 'null';

  return '''
{
  "asOf": "2026-12-05",
  "vehicle": {
    "id": $vehicleId, "vehicleNumber": "DHAKA-GA-11-1234",
    "vehicleType": "MICROBUS", "brand": "Toyota", "model": "Hiace",
    "manufacturingYear": 2019, "color": "White", "fuelType": "DIESEL",
    "seatingCapacity": 12, "currentOdometer": 84000,
    "hasPhoto": $hasPhoto,
    "photoUpdatedAt": ${photoUpdatedAt == null ? 'null' : '"$photoUpdatedAt"'},
    "driverId": ${withDriver ? 7 : 'null'},
    "driverName": ${withDriver ? '"Rahim Uddin"' : (vehicleContact == null ? 'null' : '"$vehicleContact"')},
    "driverPhone": ${withDriver ? '"01710000000"' : 'null'},
    "status": "$status",
    "createdAt": "2026-02-01T09:00:00", "updatedAt": "2026-12-01T09:00:00"
  },
  "driver": ${withDriver ? driver : 'null'},
  "documents": {
    "total": $documentTotal, "expired": $expired,
    "expiringSoon": $expiringSoon, "valid": $valid, "noExpiry": $noExpiry,
    "archived": $archived, "warningDays": 30,
    "nextToExpire": $nextPaper
  },
  "maintenance": {
    "totalRecords": $serviceCount,
    "totalCost": ${totalCost ?? 'null'},
    "lastService": $lastService,
    "nextServiceDate": ${nextServiceDate == null ? 'null' : '"$nextServiceDate"'},
    "daysUntilNextService": ${daysUntilNextService ?? 'null'}
  },
  "assignments": {"total": $assignmentTotal, "current": $spell},
  "alerts": [${alerts.join(',')}]
}
''';
}

String alertJson({
  String type = 'DOCUMENT_EXPIRED',
  String severity = 'CRITICAL',
  String reference = 'INSURANCE',
  int days = -6,
  bool withDriver = false,
}) {
  return '''
{
  "type": "$type", "severity": "$severity",
  "vehicleId": 4, "vehicleNumber": "DHAKA-GA-11-1234",
  "driverId": ${withDriver ? 7 : 'null'},
  "driverName": ${withDriver ? '"Rahim Uddin"' : 'null'},
  "referenceId": 11, "referenceType": "$reference",
  "dueDate": "2026-11-29", "daysRemaining": $days
}''';
}

/// A one-pixel PNG, so an image really decodes rather than being faked.
final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAFAAH/'
  'q842iQAAAABJRU5ErkJggg==',
);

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

  Future<ProviderContainer> pumpOverview(
    WidgetTester tester, {
    String? overview,
    int overviewStatus = 200,
    ResponseBody Function(RequestOptions)? photo,
    Size size = const Size(1400, 1400),
    VoidCallback? onClose,
    VoidCallback? onDeleted,
  }) async {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = size;
    view.devicePixelRatio = 1;

    adapter = RecordingAdapter((options) {
      if (options.path.contains('/photo')) {
        return (photo ?? (_) => bytesResponse(_png, contentType: 'image/png'))(
          options,
        );
      }
      if (options.path.contains('/overview')) {
        return jsonResponse(
          overview ?? overviewJson(),
          statusCode: overviewStatus,
        );
      }
      if (options.path.endsWith('/status') && options.method == 'GET') {
        // What the actions sheet reads to build its menu.
        return jsonResponse('''
{
  "vehicleId": 4, "vehicleNumber": "DHAKA-GA-11-1234", "status": "AVAILABLE",
  "allowedTransitions": ["IN_USE", "MAINTENANCE", "INACTIVE"],
  "driverAssigned": false
}''');
      }
      if (options.method == 'PUT') {
        // A status change answers with the vehicle, not an overview.
        return jsonResponse('''
{
  "id": 4, "vehicleNumber": "DHAKA-GA-11-1234", "vehicleType": "MICROBUS",
  "brand": "Toyota", "model": "Hiace", "manufacturingYear": 2019,
  "color": "White", "fuelType": "DIESEL", "seatingCapacity": 12,
  "currentOdometer": 84000, "hasPhoto": false, "photoUpdatedAt": null,
  "driverId": null, "driverName": null, "driverPhone": null,
  "status": "MAINTENANCE", "createdAt": null, "updatedAt": null
}''');
      }
      if (options.method == 'DELETE') {
        return emptyResponse();
      }
      return jsonResponse('{"content":[],"hasNext":false,"totalElements":0}');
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
          home: VehicleOverviewScreen(
            vehicleId: 4,
            onClose: onClose,
            onDeleted: onDeleted,
          ),
        ),
      ),
    );
    await tester.pump();
    return ProviderScope.containerOf(
      tester.element(find.byType(VehicleOverviewScreen)),
    );
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 150));
    });
    await tester.pump();
    await tester.pumpAndSettle(const Duration(milliseconds: 20));
  }

  group('while it loads', () {
    testWidgets('it shows the shape of the page, not a spinner', (
      tester,
    ) async {
      await pumpOverview(tester);

      expect(find.byType(LoadingSkeleton), findsOneWidget);
      expect(find.text('Loading'), findsOneWidget);

      await settle(tester);
    });
  });

  group('the whole page comes from one request', () {
    testWidgets('and names the day the server counted against', (
      tester,
    ) async {
      await pumpOverview(tester);
      await settle(tester);

      // One request for the page, plus the photo only when there is one.
      final overviewCalls = adapter.requests
          .where((request) => request.path.contains('/overview'))
          .length;
      expect(overviewCalls, 1);
      expect(
        find.textContaining('as counted on 5 December 2026'),
        findsOneWidget,
      );
      expect(find.text('DHAKA-GA-11-1234'), findsOneWidget);
    });

    testWidgets('the recorded facts are shown, and the gaps as gaps', (
      tester,
    ) async {
      await pumpOverview(tester);
      await settle(tester);

      expect(find.text('Microbus'), findsWidgets);
      expect(find.text('Diesel'), findsWidgets);
      expect(find.text('84,000 km'), findsWidgets);
      expect(find.text('Available'), findsOneWidget);
    });

    testWidgets('a failure that might pass offers a retry', (tester) async {
      await pumpOverview(
        tester,
        overview:
            '{"status":500,"error":"Internal Server Error",'
            '"message":"Something broke on our side"}',
        overviewStatus: 500,
      );
      await settle(tester);
      final attempts = adapter.requests
          .where((request) => request.path.contains('/overview'))
          .length;

      expect(find.byType(ErrorView), findsOneWidget);
      expect(find.textContaining('Something broke on our side'), findsOneWidget);

      await tester.tap(find.text('Try again'));
      await settle(tester);

      expect(
        adapter.requests
            .where((request) => request.path.contains('/overview'))
            .length,
        greaterThan(attempts),
      );
    });

    testWidgets('a vehicle that is gone says so, and offers no retry', (
      tester,
    ) async {
      await pumpOverview(
        tester,
        overview:
            '{"status":404,"error":"Not Found",'
            '"message":"Vehicle not found with id: 4"}',
        overviewStatus: 404,
      );
      await settle(tester);

      expect(find.textContaining('Vehicle not found'), findsOneWidget);
      // Asking again will not bring it back, and a button that cannot help is
      // worse than none.
      expect(find.text('Try again'), findsNothing);
    });
  });

  group('the photo', () {
    testWidgets('is asked for only when the vehicle says it has one', (
      tester,
    ) async {
      await pumpOverview(tester);
      await settle(tester);

      expect(
        adapter.requests.where((r) => r.path.contains('/photo')),
        isEmpty,
      );
      expect(find.text('No photo'), findsOneWidget);
    });

    testWidgets('is read through the client, because it needs the token', (
      tester,
    ) async {
      await pumpOverview(
        tester,
        overview: overviewJson(
          hasPhoto: true,
          photoUpdatedAt: '2026-11-30T10:00:00',
        ),
      );
      await settle(tester);

      expect(
        adapter.requests.where((r) => r.path.contains('/photo')),
        hasLength(1),
      );
      expect(find.byType(Image), findsWidgets);
      expect(find.text('No photo'), findsNothing);
    });

    testWidgets('a photo that cannot be read says so, rather than nothing', (
      tester,
    ) async {
      await pumpOverview(
        tester,
        overview: overviewJson(
          hasPhoto: true,
          photoUpdatedAt: '2026-11-30T10:00:00',
        ),
        photo: (_) => jsonResponse(
          '{"status":500,"error":"Internal Server Error",'
          '"message":"disk is unhappy"}',
          statusCode: 500,
        ),
      );
      await settle(tester);

      // An empty frame would read as "there is no photo", which is a
      // different fact.
      expect(find.text('The photo could not be read'), findsOneWidget);
    });

    testWidgets('when the photo is replaced, a new copy is fetched', (
      tester,
    ) async {
      final container = await pumpOverview(
        tester,
        overview: overviewJson(
          hasPhoto: true,
          photoUpdatedAt: '2026-11-30T10:00:00',
        ),
      );
      await settle(tester);
      expect(
        adapter.requests.where((r) => r.path.contains('/photo')),
        hasLength(1),
      );

      // The photo URL carries no version, so `photoUpdatedAt` is what tells a
      // client its copy is stale - and it is part of the cache key.
      container.listen(
        vehiclePhotoProvider(
          const PhotoRef(4, null),
        ),
        (_, _) {},
      );
      await settle(tester);

      expect(
        adapter.requests.where((r) => r.path.contains('/photo')),
        hasLength(2),
      );
    });
  });

  group('the papers', () {
    testWidgets('are counted in rows, with the server\'s own buckets', (
      tester,
    ) async {
      await pumpOverview(tester);
      await settle(tester);

      expect(find.text('Expired'), findsWidgets);
      expect(find.text('Expiring soon'), findsWidgets);
      expect(find.textContaining('within 30 days'), findsOneWidget);
      // The archive is named, because a renewed paper leaves the current set
      // and the total would otherwise look as though papers had vanished.
      expect(find.textContaining('2 are kept'), findsOneWidget);
    });

    testWidgets('name the one to renew first, lapsed ones included', (
      tester,
    ) async {
      await pumpOverview(tester);
      await settle(tester);

      // The backend picks this: a paper that lapsed last month is more urgent
      // than one lapsing next week, and the screen shows one line.
      expect(find.text('Renew first: Insurance'), findsOneWidget);
      expect(find.textContaining('6 days'), findsWidgets);
    });

    testWidgets('a vehicle with no papers says so', (tester) async {
      await pumpOverview(
        tester,
        overview: overviewJson(
          documentTotal: 0,
          expired: 0,
          expiringSoon: 0,
          valid: 0,
          noExpiry: 0,
          archived: 0,
          nextToExpire: null,
        ),
      );
      await settle(tester);

      expect(
        find.text('No papers have been recorded for this vehicle.'),
        findsOneWidget,
      );
      expect(find.text('Renew first: Insurance'), findsNothing);
    });
  });

  group('the services', () {
    testWidgets('show the last one and the plan it left behind', (
      tester,
    ) async {
      await pumpOverview(tester);
      await settle(tester);

      expect(find.text('Oil change'), findsWidgets);
      expect(find.text('Mirpur Auto'), findsOneWidget);
      expect(find.text('81,500 km'), findsWidgets);
      expect(find.textContaining('in 36 days'), findsOneWidget);
    });

    testWidgets('print no currency, because the backend names none', (
      tester,
    ) async {
      await pumpOverview(tester);
      await settle(tester);

      expect(find.textContaining('48,250.5'), findsOneWidget);
      expect(find.textContaining('৳'), findsNothing);
      expect(find.textContaining('BDT'), findsNothing);
      expect(find.textContaining('\$'), findsNothing);
    });

    testWidgets('an overdue plan is said as overdue', (tester) async {
      await pumpOverview(
        tester,
        overview: overviewJson(
          nextServiceDate: '2026-11-25',
          daysUntilNextService: -10,
        ),
      );
      await settle(tester);

      // The day count is the server's; the app never subtracts dates.
      expect(find.textContaining('overdue by 10 days'), findsOneWidget);
    });

    testWidgets('a vehicle never serviced says so, with no invented plan', (
      tester,
    ) async {
      await pumpOverview(
        tester,
        overview: overviewJson(
          serviceCount: 0,
          totalCost: null,
          withLastService: false,
          nextServiceDate: null,
          daysUntilNextService: null,
        ),
      );
      await settle(tester);

      expect(find.textContaining('never been serviced'), findsOneWidget);
      expect(find.textContaining('Next service'), findsNothing);
    });
  });

  group('the driver', () {
    testWidgets('is named, with the spell the server counted', (tester) async {
      await pumpOverview(
        tester,
        overview: overviewJson(withDriver: true, withCurrentSpell: true),
      );
      await settle(tester);

      expect(find.text('Rahim Uddin'), findsWidgets);
      expect(find.text('DL-77-1234'), findsOneWidget);
      expect(find.text('15 days'), findsOneWidget);
      expect(find.textContaining('2 spells'), findsOneWidget);
    });

    testWidgets('an unassigned vehicle says so', (tester) async {
      await pumpOverview(tester);
      await settle(tester);

      expect(
        find.text('Nobody is assigned to this vehicle.'),
        findsOneWidget,
      );
    });

    testWidgets('a recorded contact is shown as a contact, not a driver', (
      tester,
    ) async {
      await pumpOverview(
        tester,
        overview: overviewJson(vehicleContact: 'Site office'),
      );
      await settle(tester);

      // The backend keeps this free text for a vehicle with nobody formally
      // assigned: somebody to ring, with no licence checked.
      expect(
        find.text('Nobody is assigned. Recorded contact: Site office.'),
        findsOneWidget,
      );
    });
  });

  group('what needs attention', () {
    testWidgets('is this vehicle\'s own share of the fleet feed', (
      tester,
    ) async {
      await pumpOverview(
        tester,
        overview: overviewJson(
          alerts: [
            alertJson(),
            alertJson(
              type: 'LICENCE_EXPIRING',
              severity: 'WARNING',
              reference: 'null',
              days: 12,
              withDriver: true,
            ),
          ],
        ),
      );
      await settle(tester);

      expect(find.byType(AlertRow), findsNWidgets(2));
      expect(find.text('Insurance expired'), findsOneWidget);
      expect(find.text('Driving licence expiring'), findsOneWidget);
    });

    testWidgets('does not repeat the vehicle number on every row', (
      tester,
    ) async {
      await pumpOverview(
        tester,
        overview: overviewJson(alerts: [alertJson()]),
      );
      await settle(tester);

      // The page is already the vehicle; the title says it once.
      expect(find.text('DHAKA-GA-11-1234'), findsOneWidget);
      expect(find.text('This vehicle'), findsOneWidget);
    });

    testWidgets('still names the driver, because a licence is a person\'s', (
      tester,
    ) async {
      await pumpOverview(
        tester,
        overview: overviewJson(
          withDriver: true,
          alerts: [
            alertJson(
              type: 'LICENCE_EXPIRED',
              reference: 'null',
              days: -3,
              withDriver: true,
            ),
          ],
        ),
      );
      await settle(tester);

      expect(find.text('Rahim Uddin'), findsWidgets);
    });

    testWidgets('nothing outstanding is said plainly', (tester) async {
      await pumpOverview(tester);
      await settle(tester);

      expect(find.text('Nothing outstanding'), findsOneWidget);
    });
  });

  group('acting on the vehicle', () {
    testWidgets('the actions sheet opens from here', (tester) async {
      await pumpOverview(tester);
      await settle(tester);

      await tester.tap(find.text('Actions'));
      await settle(tester);

      expect(find.text('Move it to'), findsOneWidget);
    });

    testWidgets('a change reloads the page it was made from', (tester) async {
      await pumpOverview(tester);
      await settle(tester);
      final before = adapter.requests
          .where((r) => r.path.contains('/overview'))
          .length;

      await tester.tap(find.text('Actions'));
      await settle(tester);
      await tester.tap(find.text('In maintenance'));
      await settle(tester);

      // The overview is a second request about the same vehicle, so it has to
      // be told; otherwise the page keeps the status it had a moment ago.
      expect(
        adapter.requests.where((r) => r.path.contains('/overview')).length,
        greaterThan(before),
      );
    });

    testWidgets('a deleted vehicle tells whoever opened the page', (
      tester,
    ) async {
      var closed = 0;
      await pumpOverview(tester, onDeleted: () => closed++);
      await settle(tester);

      await tester.tap(find.text('Actions'));
      await settle(tester);
      await tester.tap(find.text('Delete vehicle'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete vehicle').last);
      await settle(tester);

      expect(closed, 1);
    });

    testWidgets('a close control appears only when there is one to use', (
      tester,
    ) async {
      await pumpOverview(tester);
      await settle(tester);
      expect(find.text('Close'), findsNothing);

      var closed = 0;
      await pumpOverview(tester, onClose: () => closed++);
      await settle(tester);

      await tester.tap(find.text('Close'));
      await tester.pump();
      expect(closed, 1);
    });
  });

  group('on a phone', () {
    testWidgets('everything fits, stacked, with the alerts first', (
      tester,
    ) async {
      await pumpOverview(
        tester,
        overview: overviewJson(
          withDriver: true,
          withCurrentSpell: true,
          hasPhoto: true,
          photoUpdatedAt: '2026-11-30T10:00:00',
          alerts: [alertJson()],
        ),
        size: const Size(390, 844),
      );
      await settle(tester);

      expect(tester.takeException(), isNull);
      expect(find.byType(VehiclePhoto), findsOneWidget);
      expect(find.text('Insurance expired'), findsOneWidget);
    });
  });
}

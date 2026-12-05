import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stark_vms_app/models/driver.dart';
import 'package:stark_vms_app/models/expiry_status.dart';
import 'package:stark_vms_app/models/maintenance_record.dart';
import 'package:stark_vms_app/models/vehicle.dart';
import 'package:stark_vms_app/network/dio_client.dart';
import 'package:stark_vms_app/providers/api_providers.dart';
import 'package:stark_vms_app/providers/assignment_providers.dart';
import 'package:stark_vms_app/providers/auth_providers.dart';
import 'package:stark_vms_app/providers/document_providers.dart';
import 'package:stark_vms_app/providers/driver_providers.dart';
import 'package:stark_vms_app/providers/export_providers.dart';
import 'package:stark_vms_app/providers/file_providers.dart';
import 'package:stark_vms_app/providers/maintenance_providers.dart';
import 'package:stark_vms_app/providers/retry_policy.dart';
import 'package:stark_vms_app/providers/vehicle_providers.dart';
import 'package:stark_vms_app/repositories/api_exception.dart';
import 'package:stark_vms_app/repositories/file_access.dart';
import 'package:stark_vms_app/repositories/session_store.dart';

import '../hive_fixture.dart';
import '../network/recording_adapter.dart';

/// A CSV as the backend sends one: UTF-8 with a byte order mark, named and
/// dated by the server.
ResponseBody csvResponse({
  String name = 'vehicles-2026-12-05.csv',
  String body = 'id,vehicleNumber\n4,DHAKA-GA-4\n',
}) {
  return ResponseBody.fromBytes(
    Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(body)]),
    200,
    headers: {
      Headers.contentTypeHeader: ['text/csv;charset=UTF-8'],
      'content-disposition': ['attachment; filename="$name"'],
    },
  );
}

/// A writer that answers from memory, which is what lets the whole export
/// path be tested without a save dialog.
class FakeFileAccess implements FileAccess {
  FakeFileAccess({this.savedPath = 'C:/downloads/vehicles-2026-12-05.csv'});

  final String? savedPath;

  int saveCalls = 0;
  String? savedAs;
  Uint8List? savedBytes;

  @override
  Future<PickedFile?> pick({List<String>? extensions}) async => null;

  @override
  Future<String?> save({
    required String suggestedName,
    required Uint8List bytes,
  }) async {
    saveCalls++;
    savedAs = suggestedName;
    savedBytes = bytes;
    return savedPath;
  }
}

/// A build with no way to write a file at all.
class NoWriter implements FileAccess {
  @override
  Future<PickedFile?> pick({List<String>? extensions}) async =>
      throw const FileAccessUnavailable('No file chooser in this build.');

  @override
  Future<String?> save({
    required String suggestedName,
    required Uint8List bytes,
  }) async => throw const FileAccessUnavailable(
    'This build cannot save files.',
  );
}

void main() {
  late HiveFixture hive;
  late RecordingAdapter adapter;

  setUp(() async {
    hive = await HiveFixture.create();
  });

  tearDown(() async {
    await hive.dispose();
  });

  Future<ProviderContainer> containerWith(
    ResponseBody Function(RequestOptions) responder, {
    FileAccess? files,
  }) async {
    final sessionBox = await hive.open(SessionStore.boxName);
    adapter = RecordingAdapter(responder);

    final container = ProviderContainer(
      retry: retryOnlyWhenUnanswered,
      overrides: [
        sessionBoxProvider.overrideWithValue(sessionBox),
        if (files != null) fileAccessProvider.overrideWithValue(files),
        dioProvider.overrideWith((ref) {
          final dio = createDioClient(
            readToken: () => null,
            onUnauthorized: () {},
          );
          dio.httpClientAdapter = adapter;
          return dio;
        }),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  RequestOptions lastRequest() => adapter.requests.last;

  group('what is exported', () {
    test('each kind asks the endpoint named after it', () async {
      final container = await containerWith(
        (_) => csvResponse(),
        files: FakeFileAccess(),
      );
      final notifier = container.read(exportProvider.notifier);

      for (final kind in ExportKind.values) {
        await notifier.run(kind);
        expect(lastRequest().path, '/export/${kind.wire}');
        expect(lastRequest().method, 'GET');
      }
    });

    test('an export is the whole filtered set, so it asks for no page',
        () async {
      final container = await containerWith(
        (_) => csvResponse(),
        files: FakeFileAccess(),
      );
      await container.read(exportProvider.notifier).run(ExportKind.vehicles);

      // The backend takes no page or size here: asking for one would be this
      // client inventing a parameter.
      expect(lastRequest().queryParameters.containsKey('page'), isFalse);
      expect(lastRequest().queryParameters.containsKey('size'), isFalse);
    });

    test('nothing is sent for a list that is not narrowed', () async {
      final container = await containerWith(
        (_) => csvResponse(),
        files: FakeFileAccess(),
      );
      await container.read(exportProvider.notifier).run(ExportKind.vehicles);

      expect(lastRequest().queryParameters, isEmpty);
    });
  });

  group('the filters are the screen\'s own', () {
    test('the vehicle list\'s filters and order travel', () async {
      final container = await containerWith(
        (_) => csvResponse(),
        files: FakeFileAccess(),
      );
      container.read(vehicleQueryProvider.notifier)
        ..setSearch('  dhaka  ')
        ..setStatus(VehicleStatus.inUse)
        ..setVehicleType(VehicleType.truck)
        ..setFuelType(FuelType.diesel)
        ..setAssigned(true)
        ..setSort('vehicleNumber', SortDir.asc);

      await container.read(exportProvider.notifier).run(ExportKind.vehicles);

      final query = lastRequest().queryParameters;
      expect(query['search'], 'dhaka');
      expect(query['status'], 'IN_USE');
      expect(query['vehicleType'], 'TRUCK');
      expect(query['fuelType'], 'DIESEL');
      expect(query['assigned'], true);
      expect(query['sortBy'], 'vehicleNumber');
      expect(query['sortDir'], 'asc');
    });

    test('the driver list\'s filters travel, licence state included', () async {
      final container = await containerWith(
        (_) => csvResponse(name: 'drivers-2026-12-05.csv'),
        files: FakeFileAccess(),
      );
      container.read(driverQueryProvider.notifier)
        ..setStatus(DriverStatus.active)
        ..setLicenceExpiryStatus(DocumentExpiryStatus.expired)
        ..setAssigned(false);

      await container.read(exportProvider.notifier).run(ExportKind.drivers);

      final query = lastRequest().queryParameters;
      expect(query['status'], 'ACTIVE');
      expect(query['licenceExpiryStatus'], 'EXPIRED');
      expect(query['assigned'], false);
    });

    test('the archive is exported as the archive, never mixed in', () async {
      final container = await containerWith(
        (_) => csvResponse(name: 'documents-2026-12-05.csv'),
        files: FakeFileAccess(),
      );
      final notifier = container.read(exportProvider.notifier);

      await notifier.run(ExportKind.documents);
      // Always sent: the list is either the papers in force or the archive,
      // and an export that quietly included both would double the rows.
      expect(lastRequest().queryParameters['archived'], false);

      container.read(documentQueryProvider.notifier).setArchived(true);
      await notifier.run(ExportKind.documents);
      expect(lastRequest().queryParameters['archived'], true);
    });

    test('the service list\'s date range travels as plain days', () async {
      final container = await containerWith(
        (_) => csvResponse(name: 'maintenance-2026-12-05.csv'),
        files: FakeFileAccess(),
      );
      container.read(maintenanceQueryProvider.notifier)
        ..setMaintenanceType(MaintenanceType.oilChange)
        ..setVehicle(4)
        ..setRange(from: DateTime(2026, 3, 1), to: DateTime(2026, 6, 30));

      await container
          .read(exportProvider.notifier)
          .run(ExportKind.maintenance);

      final query = lastRequest().queryParameters;
      expect(query['maintenanceType'], 'OIL_CHANGE');
      expect(query['vehicleId'], 4);
      expect(query['from'], '2026-03-01');
      expect(query['to'], '2026-06-30');
    });

    test('the assignment history\'s three-valued filter travels', () async {
      final container = await containerWith(
        (_) => csvResponse(name: 'assignments-2026-12-05.csv'),
        files: FakeFileAccess(),
      );
      container.read(assignmentQueryProvider.notifier)
        ..setActive(false)
        ..setDriver(7)
        ..setFrom(DateTime(2026, 1, 1));

      await container
          .read(exportProvider.notifier)
          .run(ExportKind.assignments);

      final query = lastRequest().queryParameters;
      expect(query['active'], false);
      expect(query['driverId'], 7);
      expect(query['from'], '2026-01-01');
      expect(query.containsKey('to'), isFalse);
    });

    test('a filter set after one export is in the next one', () async {
      final container = await containerWith(
        (_) => csvResponse(),
        files: FakeFileAccess(),
      );
      final notifier = container.read(exportProvider.notifier);

      await notifier.run(ExportKind.vehicles);
      expect(lastRequest().queryParameters.containsKey('status'), isFalse);

      // Read at the moment of the export, not captured when the button was
      // built: a spreadsheet that disagreed with the screen it was taken from
      // would be worse than no spreadsheet.
      container
          .read(vehicleQueryProvider.notifier)
          .setStatus(VehicleStatus.maintenance);
      await notifier.run(ExportKind.vehicles);
      expect(lastRequest().queryParameters['status'], 'MAINTENANCE');
    });
  });

  group('the file', () {
    test('is saved under the name and date the server gave it', () async {
      final files = FakeFileAccess();
      final container = await containerWith(
        (_) => csvResponse(name: 'vehicles-2026-12-05.csv'),
        files: files,
      );

      final result = await container
          .read(exportProvider.notifier)
          .run(ExportKind.vehicles);

      expect(files.saveCalls, 1);
      expect(files.savedAs, 'vehicles-2026-12-05.csv');
      expect(result!.file.fileName, 'vehicles-2026-12-05.csv');
      expect(result.savedAs, 'C:/downloads/vehicles-2026-12-05.csv');
      expect(result.kept, isTrue);
    });

    test('keeps the byte order mark the server wrote', () async {
      final files = FakeFileAccess();
      final container = await containerWith(
        (_) => csvResponse(),
        files: files,
      );

      await container.read(exportProvider.notifier).run(ExportKind.vehicles);

      // Stripping it would leave a spreadsheet opening the file as the wrong
      // encoding, which is the whole reason the backend writes one.
      expect(files.savedBytes!.sublist(0, 3), [0xEF, 0xBB, 0xBF]);
    });

    test('dismissing the save dialog is an answer, not a failure', () async {
      final files = FakeFileAccess(savedPath: null);
      final container = await containerWith(
        (_) => csvResponse(),
        files: files,
      );

      final result = await container
          .read(exportProvider.notifier)
          .run(ExportKind.vehicles);

      expect(files.saveCalls, 1);
      expect(result!.kept, isFalse);
      expect(result.savedAs, isNull);
    });

    test('a build with no file writer says so, and says nothing of the server',
        () async {
      final container = await containerWith(
        (_) => csvResponse(),
        files: NoWriter(),
      );

      await expectLater(
        container.read(exportProvider.notifier).run(ExportKind.vehicles),
        throwsA(isA<FileAccessUnavailable>()),
      );
      // The rows were read; there is simply nowhere to put them.
      expect(adapter.requests.last.path, '/export/vehicles');
    });
  });

  group('when the server refuses', () {
    test('too many rows is raised in the server\'s own words', () async {
      final container = await containerWith(
        (_) => jsonResponse(
          '{"status":400,"error":"Bad Request",'
          '"message":"This export would contain 12000 rows, which is more '
          'than the limit of 10000. Narrow it with the filters and try again"}',
          statusCode: 400,
        ),
        files: FakeFileAccess(),
      );

      await expectLater(
        container.read(exportProvider.notifier).run(ExportKind.vehicles),
        throwsA(
          isA<ApiException>().having(
            (error) => error.message,
            'message',
            allOf(
              contains('12000 rows'),
              contains('limit of 10000'),
              contains('Narrow it with the filters'),
            ),
          ),
        ),
      );
    });

    test('a refusal writes nothing to disk', () async {
      final files = FakeFileAccess();
      final container = await containerWith(
        (_) => jsonResponse(
          '{"status":400,"error":"Bad Request","message":"Too many rows"}',
          statusCode: 400,
        ),
        files: files,
      );

      await expectLater(
        container.read(exportProvider.notifier).run(ExportKind.drivers),
        throwsA(isA<ApiException>()),
      );
      expect(files.saveCalls, 0);
    });

    test('an answer that is not a CSV is not written out as one', () async {
      final files = FakeFileAccess();
      final container = await containerWith(
        (_) => ResponseBody.fromBytes(
          Uint8List.fromList(utf8.encode('<html>Signed out</html>')),
          200,
          headers: {
            Headers.contentTypeHeader: ['text/html'],
          },
        ),
        files: files,
      );

      await expectLater(
        container.read(exportProvider.notifier).run(ExportKind.vehicles),
        throwsA(
          isA<ApiException>().having(
            (error) => error.message,
            'message',
            contains('instead of a CSV'),
          ),
        ),
      );
      // A file that will not open is worse than no file.
      expect(files.saveCalls, 0);
    });
  });

  group('while one runs', () {
    test('the kind running is the state, and it clears afterwards', () async {
      final container = await containerWith(
        (_) => csvResponse(),
        files: FakeFileAccess(),
      );

      expect(container.read(exportProvider), isNull);
      final running = container
          .read(exportProvider.notifier)
          .run(ExportKind.drivers);
      expect(container.read(exportProvider), ExportKind.drivers);

      await running;
      expect(container.read(exportProvider), isNull);
    });

    test('a second export is refused rather than queued', () async {
      final container = await containerWith(
        (_) => csvResponse(),
        files: FakeFileAccess(),
      );
      final notifier = container.read(exportProvider.notifier);

      final first = notifier.run(ExportKind.vehicles);
      final second = await notifier.run(ExportKind.drivers);

      // Null, not a second file: two downloads at once from one button press
      // is not what anybody asked for.
      expect(second, isNull);
      await first;
      expect(
        adapter.requests.where((r) => r.path.startsWith('/export/')).length,
        1,
      );
    });

    test('the state clears even when the export is refused', () async {
      final container = await containerWith(
        (_) => jsonResponse(
          '{"status":400,"error":"Bad Request","message":"Too many rows"}',
          statusCode: 400,
        ),
        files: FakeFileAccess(),
      );

      await expectLater(
        container.read(exportProvider.notifier).run(ExportKind.vehicles),
        throwsA(isA<ApiException>()),
      );
      // Otherwise one refusal would leave every export button dead.
      expect(container.read(exportProvider), isNull);
    });
  });
}

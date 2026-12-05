import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stark_vms_app/config/api_config.dart';
import 'package:stark_vms_app/models/expiry_status.dart';
import 'package:stark_vms_app/models/vehicle_document.dart';
import 'package:stark_vms_app/network/dio_client.dart';
import 'package:stark_vms_app/providers/api_providers.dart';
import 'package:stark_vms_app/providers/auth_providers.dart';
import 'package:stark_vms_app/providers/document_providers.dart';
import 'package:stark_vms_app/providers/retry_policy.dart';
import 'package:stark_vms_app/providers/vehicle_providers.dart' show SortDir;
import 'package:stark_vms_app/repositories/api_exception.dart';
import 'package:stark_vms_app/repositories/session_store.dart';

import '../hive_fixture.dart';
import '../network/recording_adapter.dart';

/// One paper as the backend sends it.
String documentJson(
  int id, {
  int vehicleId = 4,
  String type = 'INSURANCE',
  String status = 'VALID',
  int? daysLeft = 200,
  String? expiry = '2027-06-30',
  bool archived = false,
  int? supersededById,
}) {
  return '''
{
  "id": $id, "vehicleId": $vehicleId, "vehicleNumber": "DHAKA-GA-$vehicleId",
  "documentType": "$type", "documentNumber": "DOC-$id",
  "issueDate": "2026-07-01",
  "expiryDate": ${expiry == null ? 'null' : '"$expiry"'},
  "expiryStatus": "$status",
  "daysUntilExpiry": ${daysLeft ?? 'null'},
  "fileName": "paper-$id.pdf", "contentType": "application/pdf",
  "fileSize": 184320, "notes": null,
  "archived": $archived, "supersededById": ${supersededById ?? 'null'},
  "uploadedAt": "2026-11-01T09:00:00", "updatedAt": "2026-12-01T09:00:00"
}''';
}

String documentPageJson(
  Iterable<int> ids, {
  required bool hasNext,
  required int total,
}) {
  return '{"content":[${ids.map((id) => documentJson(id)).join(',')}],'
      '"hasNext":$hasNext,"totalElements":$total}';
}

/// The form fields that travelled beside the file.
///
/// They are multipart parts, not query parameters: the backend binds them with
/// `@RequestParam` on a multipart POST, which reads form fields too.
Map<String, String> partsOf(RequestOptions request) {
  final data = request.data;
  if (data is! FormData) {
    return const {};
  }
  return {for (final field in data.fields) field.key: field.value};
}

final _bytes = PickedBytes(
  name: 'insurance.pdf',
  bytes: Uint8List.fromList(const [1, 2, 3, 4]),
  contentType: 'application/pdf',
);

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
    ResponseBody Function(RequestOptions) responder,
  ) async {
    final sessionBox = await hive.open(SessionStore.boxName);
    adapter = RecordingAdapter(responder);

    final container = ProviderContainer(
      retry: retryOnlyWhenUnanswered,
      overrides: [
        sessionBoxProvider.overrideWithValue(sessionBox),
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
    container.listen(documentListProvider, (_, _) {});
    return container;
  }

  group('the query', () {
    test('two identical queries are the same value, so nothing refetches', () {
      const first = DocumentQuery(
        documentType: DocumentType.insurance,
        expiryStatus: DocumentExpiryStatus.expired,
      );
      const second = DocumentQuery(
        documentType: DocumentType.insurance,
        expiryStatus: DocumentExpiryStatus.expired,
      );

      expect(first, second);
      expect(first.hashCode, second.hashCode);
    });

    test('the archive is not counted as a filter', () {
      const current = DocumentQuery();
      const archive = DocumentQuery(archived: true);

      // It is a different list, not a narrowing of this one: the backend
      // always applies it, and the count line says which list is being read.
      expect(archive.activeFilters, 0);
      expect(archive.isNarrowed, isFalse);
      expect(current.activeFilters, 0);
    });

    test('the filter count includes the search and the vehicle', () {
      const query = DocumentQuery(
        search: 'INS-99',
        documentType: DocumentType.insurance,
        expiryStatus: DocumentExpiryStatus.expiringSoon,
        vehicleId: 4,
        archived: true,
      );

      expect(query.activeFilters, 4);
      expect(query.isNarrowed, isTrue);
    });

    test('clearing the filters keeps the order and the list being read', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(documentQueryProvider.notifier)
        ..setSort('expiryDate', SortDir.desc)
        ..setArchived(true)
        ..setDocumentType(DocumentType.taxToken)
        ..setVehicle(7);

      notifier.clearFilters();

      final query = container.read(documentQueryProvider);
      expect(query.documentType, isNull);
      expect(query.vehicleId, isNull);
      // Still the archive: clearing a filter is not a way out of it.
      expect(query.archived, isTrue);
      expect(query.sortBy, 'expiryDate');
      expect(query.sortDir, SortDir.desc);
    });

    test('an empty search box is no search at all', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(documentQueryProvider.notifier);

      notifier.setSearch('  INS-7 ');
      expect(container.read(documentQueryProvider).search, 'INS-7');

      notifier.setSearch('  ');
      expect(container.read(documentQueryProvider).search, isNull);
    });
  });

  group('what goes out on the wire', () {
    test('every filter is a query parameter, and nothing else is sent',
        () async {
      final container = await containerWith(
        (_) =>
            jsonResponse(documentPageJson(const [1], hasNext: false, total: 1)),
      );

      container.read(documentQueryProvider.notifier)
        ..setSearch('INS-7')
        ..setDocumentType(DocumentType.insurance)
        ..setExpiryStatus(DocumentExpiryStatus.expiringSoon)
        ..setVehicle(4)
        ..setArchived(true)
        ..setSort('expiryDate', SortDir.asc);

      await container.read(documentListProvider.future);

      expect(queryOf(adapter.lastRequest), {
        'page': 0,
        'size': ApiConfig.defaultPageSize,
        'search': 'INS-7',
        'documentType': 'INSURANCE',
        'expiryStatus': 'EXPIRING_SOON',
        'vehicleId': 4,
        'archived': true,
        'sortBy': 'expiryDate',
        'sortDir': 'asc',
      });
    });

    test('the fleet-wide list is read, never one vehicle at a time', () async {
      final container = await containerWith(
        (_) =>
            jsonResponse(documentPageJson(const [1], hasNext: false, total: 1)),
      );

      await container.read(documentListProvider.future);

      // `/api/documents`, not `/api/vehicles/{id}/documents`: the question is
      // what is about to lapse across the fleet.
      expect(adapter.lastRequest.path, contains('/documents'));
      expect(adapter.lastRequest.path, isNot(contains('/vehicles/')));
    });

    test('an unchosen order sends no sort at all', () async {
      final container = await containerWith(
        (_) =>
            jsonResponse(documentPageJson(const [1], hasNext: false, total: 1)),
      );

      await container.read(documentListProvider.future);

      // The backend's own default is soonest to lapse first; copying that
      // into the client is how it would later disagree.
      expect(queryOf(adapter.lastRequest).containsKey('sortBy'), isFalse);
      expect(queryOf(adapter.lastRequest).containsKey('sortDir'), isFalse);
    });

    test('switching to the archive starts the list again', () async {
      final container = await containerWith(
        (_) => jsonResponse(
          documentPageJson(
            List.generate(ApiConfig.defaultPageSize, (i) => i + 1),
            hasNext: true,
            total: 40,
          ),
        ),
      );

      await container.read(documentListProvider.future);
      await container.read(documentListProvider.notifier).loadMore();

      container.read(documentQueryProvider.notifier).setArchived(true);
      await container.read(documentListProvider.future);

      expect(adapter.requests.last.queryParameters['page'], 0);
      expect(adapter.requests.last.queryParameters['archived'], true);
    });
  });

  group('paging', () {
    test('the next page is appended, and asked for by page', () async {
      final container = await containerWith((options) {
        final page = options.queryParameters['page'] as int;
        return jsonResponse(
          page == 0
              ? documentPageJson(
                  List.generate(ApiConfig.defaultPageSize, (i) => i + 1),
                  hasNext: true,
                  total: 22,
                )
              : documentPageJson(const [21, 22], hasNext: false, total: 22),
        );
      });

      await container.read(documentListProvider.future);
      await container.read(documentListProvider.notifier).loadMore();

      final list = container.read(documentListProvider).value!;
      expect(list.documents, hasLength(22));
      expect(list.hasNext, isFalse);
      expect(adapter.requests.last.queryParameters['page'], 1);
    });

    test('a failed next page keeps the rows already read', () async {
      final container = await containerWith((options) {
        if (options.queryParameters['page'] == 1) {
          return jsonResponse(
            '{"status":500,"error":"Internal Server Error",'
            '"message":"Something broke"}',
            statusCode: 500,
          );
        }
        return jsonResponse(
          documentPageJson(
            List.generate(ApiConfig.defaultPageSize, (i) => i + 1),
            hasNext: true,
            total: 40,
          ),
        );
      });

      await container.read(documentListProvider.future);
      await container.read(documentListProvider.notifier).loadMore();

      final list = container.read(documentListProvider).value!;
      expect(list.documents, hasLength(ApiConfig.defaultPageSize));
      expect(list.moreFailure, isA<ApiException>());
      expect(list.hasNext, isTrue);
    });
  });

  group('uploading', () {
    test('the file and the details go in one multipart request', () async {
      final container = await containerWith((options) {
        if (options.method == 'POST') {
          return jsonResponse(documentJson(9), statusCode: 201);
        }
        return jsonResponse(
          documentPageJson(const [1], hasNext: false, total: 1),
        );
      });

      await container.read(documentListProvider.future);

      await container.read(documentListProvider.notifier).upload(
        4,
        details: DocumentUpload(
          documentType: DocumentType.insurance,
          documentNumber: 'INS-2027',
          issueDate: DateTime(2026, 7, 1),
          expiryDate: DateTime(2027, 6, 30),
        ),
        file: _bytes,
      );

      final post = adapter.requests.firstWhere((r) => r.method == 'POST');
      // Scoped to the vehicle that owns the paper: writing is never
      // fleet-wide, because the backend has no fleet-wide write.
      expect(post.path, '/vehicles/4/documents');
      expect(post.data, isA<FormData>());
      expect((post.data as FormData).files.single.key, 'file');

      final parts = partsOf(post);
      expect(parts['documentType'], 'INSURANCE');
      expect(parts['documentNumber'], 'INS-2027');
      // Days, not instants: every date in this API is a plain day.
      expect(parts['expiryDate'], '2027-06-30');
    });

    test('a successful upload reloads the list rather than guessing where the '
        'new paper sorts', () async {
      final container = await containerWith((options) {
        if (options.method == 'POST') {
          return jsonResponse(documentJson(9), statusCode: 201);
        }
        return jsonResponse(
          documentPageJson(const [1], hasNext: false, total: 1),
        );
      });

      await container.read(documentListProvider.future);
      final before = adapter.requests.length;

      await container.read(documentListProvider.notifier).upload(
        4,
        details: const DocumentUpload(documentType: DocumentType.insurance),
        file: _bytes,
      );
      await container.read(documentListProvider.future);

      // The list is ordered by expiry date, so a new paper's place in it is
      // the server's to decide.
      expect(adapter.requests.length, greaterThan(before + 1));
      expect(adapter.requests.last.method, 'GET');
    });

    test('a refused upload is thrown in the backend\'s own words', () async {
      final container = await containerWith((options) {
        if (options.method == 'POST') {
          return jsonResponse(
            '{"status":400,"error":"Bad Request","message":'
            '"Unsupported file type \'text/plain\'. Allowed values: '
            'application/pdf"}',
            statusCode: 400,
          );
        }
        return jsonResponse(
          documentPageJson(const [1], hasNext: false, total: 1),
        );
      });

      await container.read(documentListProvider.future);

      await expectLater(
        container.read(documentListProvider.notifier).upload(
          4,
          details: const DocumentUpload(documentType: DocumentType.other),
          file: _bytes,
        ),
        throwsA(
          isA<ApiException>().having(
            (error) => error.message,
            'message',
            contains('Allowed values: application/pdf'),
          ),
        ),
      );
    });
  });

  group('renewing', () {
    test('sends no document type, because a renewal inherits it', () async {
      final container = await containerWith((options) {
        if (options.method == 'POST') {
          return jsonResponse(documentJson(10), statusCode: 201);
        }
        return jsonResponse(
          documentPageJson(const [1], hasNext: false, total: 1),
        );
      });

      await container.read(documentListProvider.future);

      await container.read(documentListProvider.notifier).renew(
        4,
        1,
        details: const DocumentUpload(
          // Passed by the form, and deliberately not sent: the backend takes
          // the type from the paper being replaced.
          documentType: DocumentType.insurance,
          documentNumber: 'INS-2028',
        ),
        file: _bytes,
      );

      final post = adapter.requests.firstWhere((r) => r.method == 'POST');
      expect(post.path, '/vehicles/4/documents/1/renew');
      final parts = partsOf(post);
      expect(parts.containsKey('documentType'), isFalse);
      expect(parts['documentNumber'], 'INS-2028');
    });

    test('reloads both lists, because two papers changed', () async {
      final container = await containerWith((options) {
        if (options.method == 'POST') {
          return jsonResponse(documentJson(10), statusCode: 201);
        }
        return jsonResponse(
          documentPageJson(const [1], hasNext: false, total: 1),
        );
      });

      await container.read(documentListProvider.future);
      final before = adapter.requests.length;

      await container.read(documentListProvider.notifier).renew(
        4,
        1,
        details: const DocumentUpload(documentType: DocumentType.insurance),
        file: _bytes,
      );
      await container.read(documentListProvider.future);

      // The old paper leaves the list in force and joins the archive.
      expect(adapter.requests.length, greaterThan(before + 1));
    });

    test('a paper already renewed is refused, naming its replacement',
        () async {
      final container = await containerWith((options) {
        if (options.method == 'POST') {
          return jsonResponse(
            '{"status":409,"error":"Conflict","message":'
            '"Document 1 was already renewed by document 10; '
            'renew that one instead"}',
            statusCode: 409,
          );
        }
        return jsonResponse(
          documentPageJson(const [1], hasNext: false, total: 1),
        );
      });

      await container.read(documentListProvider.future);

      await expectLater(
        container.read(documentListProvider.notifier).renew(
          4,
          1,
          details: const DocumentUpload(documentType: DocumentType.insurance),
          file: _bytes,
        ),
        throwsA(
          isA<ApiException>().having(
            (error) => error.message,
            'message',
            contains('renew that one instead'),
          ),
        ),
      );
    });
  });

  group('correcting the details', () {
    test('repaints the row when nothing about the order can have changed',
        () async {
      final container = await containerWith((options) {
        if (options.method == 'PUT') {
          return jsonResponse(documentJson(2, type: 'INSURANCE'));
        }
        return jsonResponse(
          documentPageJson(const [1, 2, 3], hasNext: false, total: 3),
        );
      });

      await container.read(documentListProvider.future);
      final before = adapter.requests.length;

      await container.read(documentListProvider.notifier).save(
        4,
        2,
        details: const DocumentUpload(
          documentType: DocumentType.insurance,
          documentNumber: 'INS-CORRECTED',
        ),
        expiryChanged: false,
      );

      expect(adapter.requests, hasLength(before + 1));
      expect(
        container.read(documentListProvider).value!.documents,
        hasLength(3),
      );
    });

    test('reloads when the expiry changed, because that is the default order',
        () async {
      final container = await containerWith((options) {
        if (options.method == 'PUT') {
          return jsonResponse(documentJson(2, expiry: '2030-01-01'));
        }
        return jsonResponse(
          documentPageJson(const [1, 2, 3], hasNext: false, total: 3),
        );
      });

      await container.read(documentListProvider.future);
      final before = adapter.requests.length;

      await container.read(documentListProvider.notifier).save(
        4,
        2,
        details: const DocumentUpload(documentType: DocumentType.insurance),
        expiryChanged: true,
      );
      await container.read(documentListProvider.future);

      // The list is sorted by expiry date even when the reader chose no
      // order, so a corrected expiry moves the row.
      expect(adapter.requests.length, greaterThan(before + 1));
    });

    test('reloads when the kind changed under a kind filter', () async {
      final container = await containerWith((options) {
        if (options.method == 'PUT') {
          return jsonResponse(documentJson(2, type: 'OTHER'));
        }
        return jsonResponse(
          documentPageJson(const [1, 2, 3], hasNext: false, total: 3),
        );
      });

      container
          .read(documentQueryProvider.notifier)
          .setDocumentType(DocumentType.insurance);
      await container.read(documentListProvider.future);
      final before = adapter.requests.length;

      await container.read(documentListProvider.notifier).save(
        4,
        2,
        details: const DocumentUpload(documentType: DocumentType.other),
        expiryChanged: false,
      );
      await container.read(documentListProvider.future);

      expect(adapter.requests.length, greaterThan(before + 1));
    });
  });

  group('deleting', () {
    test('reloads rather than dropping a row, because what it renewed comes '
        'back', () async {
      final container = await containerWith((options) {
        if (options.method == 'DELETE') {
          return emptyResponse();
        }
        return jsonResponse(
          documentPageJson(const [1, 2, 3], hasNext: false, total: 3),
        );
      });

      await container.read(documentListProvider.future);
      final before = adapter.requests.length;

      await container.read(documentListProvider.notifier).delete(4, 2);
      await container.read(documentListProvider.future);

      final deletes = adapter.requests.where((r) => r.method == 'DELETE');
      expect(deletes.single.path, '/vehicles/4/documents/2');
      // A paper the deleted one replaced becomes current again, so the list
      // can gain a row as well as lose one.
      expect(adapter.requests.length, greaterThan(before + 1));
    });
  });

  group("one vehicle's own papers", () {
    test('are read from the vehicle-scoped endpoint', () async {
      final container = await containerWith(
        (_) =>
            jsonResponse(documentPageJson(const [1], hasNext: false, total: 1)),
      );
      const request = VehicleDocumentsRef(4);
      container.listen(vehicleDocumentsProvider(request), (_, _) {});

      await container.read(vehicleDocumentsProvider(request).future);

      expect(adapter.lastRequest.path, '/vehicles/4/documents');
      expect(adapter.lastRequest.queryParameters['archived'], false);
    });

    test('the archive is a separate ask, and a separate cache entry', () async {
      final container = await containerWith(
        (_) =>
            jsonResponse(documentPageJson(const [1], hasNext: false, total: 1)),
      );
      const current = VehicleDocumentsRef(4);
      const archived = VehicleDocumentsRef(4, archived: true);
      container.listen(vehicleDocumentsProvider(current), (_, _) {});
      container.listen(vehicleDocumentsProvider(archived), (_, _) {});

      await container.read(vehicleDocumentsProvider(current).future);
      await container.read(vehicleDocumentsProvider(archived).future);

      // Two requests of its own, because the value equality of the ref says
      // these are two different questions. (The fleet list has its own.)
      final scoped = adapter.requests.where(
        (request) => request.path == '/vehicles/4/documents',
      );
      expect(scoped, hasLength(2));
      expect(scoped.last.queryParameters['archived'], true);
    });
  });

  group('the scan', () {
    test('is fetched only when it is asked for, and keeps the server\'s name',
        () async {
      final container = await containerWith((options) {
        if (options.path.endsWith('/file')) {
          return ResponseBody.fromBytes(
            const [37, 80, 68, 70],
            200,
            headers: {
              'content-type': ['application/pdf'],
              'content-disposition': [
                'attachment; filename="insurance-2027.pdf"',
              ],
            },
          );
        }
        return jsonResponse(
          documentPageJson(const [1], hasNext: false, total: 1),
        );
      });

      await container.read(documentListProvider.future);
      // Reading the list downloads nothing.
      expect(adapter.requests.where((r) => r.path.endsWith('/file')), isEmpty);

      const request = DocumentFileRef(4, 1);
      container.listen(documentFileProvider(request), (_, _) {});
      final file = await container.read(documentFileProvider(request).future);

      expect(file.fileName, 'insurance-2027.pdf');
      expect(file.bytes, hasLength(4));
    });
  });
}

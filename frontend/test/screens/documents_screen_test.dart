import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:stark_vms_app/config/app_theme.dart';
import 'package:stark_vms_app/models/expiry_status.dart';
import 'package:stark_vms_app/models/vehicle_document.dart';
import 'package:stark_vms_app/network/dio_client.dart';
import 'package:stark_vms_app/providers/api_providers.dart';
import 'package:stark_vms_app/providers/auth_providers.dart';
import 'package:stark_vms_app/providers/document_providers.dart';
import 'package:stark_vms_app/providers/retry_policy.dart';
import 'package:stark_vms_app/providers/theme_providers.dart';
import 'package:stark_vms_app/repositories/prefs_store.dart';
import 'package:stark_vms_app/repositories/session_store.dart';
import 'package:stark_vms_app/screens/documents_screen.dart';
import 'package:stark_vms_app/widgets/document_row.dart';
import 'package:stark_vms_app/widgets/empty_state.dart';
import 'package:stark_vms_app/widgets/error_view.dart';
import 'package:stark_vms_app/widgets/loading_skeletons.dart';

import '../hive_fixture.dart';
import '../network/recording_adapter.dart';

/// The sortable fields the backend reports for documents, with one it reports
/// that this screen has no wording for.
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
    "documents": {
      "sortableFields": ["expiryDate", "vehicleNumber", "fileSize", "unheardOf"],
      "defaultSortBy": "expiryDate", "defaultSortDir": "asc"
    },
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

String documentJson(int id, {bool archived = false}) {
  return '''
{
  "id": $id, "vehicleId": 4, "vehicleNumber": "DHAKA-GA-4",
  "documentType": "INSURANCE", "documentNumber": "DOC-$id",
  "issueDate": "2026-07-01", "expiryDate": "2027-06-30",
  "expiryStatus": "VALID", "daysUntilExpiry": 200,
  "fileName": "paper-$id.pdf", "contentType": "application/pdf",
  "fileSize": 184320, "notes": null,
  "archived": $archived, "supersededById": ${archived ? 99 : 'null'},
  "uploadedAt": "2026-11-01T09:00:00", "updatedAt": "2026-12-01T09:00:00"
}''';
}

String pageJson(Iterable<int> ids, {bool hasNext = false, int? total}) {
  return '{"content":[${ids.map((id) => documentJson(id)).join(',')}],'
      '"hasNext":$hasNext,"totalElements":${total ?? ids.length}}';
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

  List<Map<String, dynamic>> listQueries() => [
    for (final request in adapter.requests)
      if (request.path == '/documents' && request.method == 'GET')
        request.queryParameters,
  ];

  Future<ProviderContainer> pumpList(
    WidgetTester tester, {
    ResponseBody Function(RequestOptions)? documents,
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
      return (documents ?? (_) => jsonResponse(pageJson(const [1, 2, 3])))(
        options,
      );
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
        child: ShadApp(theme: AppTheme.light(), home: const DocumentsScreen()),
      ),
    );
    await tester.pump();
    return ProviderScope.containerOf(
      tester.element(find.byType(DocumentsScreen)),
    );
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 120));
    });
    await tester.pump();
    await tester.pumpAndSettle(const Duration(milliseconds: 20));
  }

  group('while it loads', () {
    testWidgets('it shows the shape of a list, not a spinner', (tester) async {
      await pumpList(tester);

      expect(find.byType(ListSkeleton), findsOneWidget);
      expect(find.text('Loading the papers'), findsOneWidget);

      await settle(tester);
    });
  });

  group('the count above the list', () {
    testWidgets("is the server's total, and says which list it is", (
      tester,
    ) async {
      await pumpList(
        tester,
        documents: (_) => jsonResponse(
          pageJson(List.generate(20, (i) => i + 1), hasNext: true, total: 140),
        ),
      );
      await settle(tester);

      expect(find.text('140 papers in force'), findsOneWidget);
    });

    testWidgets('the archive says so, so the two counts cannot be confused', (
      tester,
    ) async {
      final container = await pumpList(
        tester,
        documents: (_) => jsonResponse(pageJson(const [1, 2], total: 7)),
      );
      await settle(tester);

      container.read(documentQueryProvider.notifier).setArchived(true);
      await settle(tester);

      expect(find.text('7 papers in the archive'), findsOneWidget);
    });

    testWidgets('says that a filter is narrowing it', (tester) async {
      final container = await pumpList(
        tester,
        documents: (_) => jsonResponse(pageJson(const [1], total: 3)),
      );
      await settle(tester);

      container
          .read(documentQueryProvider.notifier)
          .setExpiryStatus(DocumentExpiryStatus.expired);
      await settle(tester);

      expect(find.text('3 papers in force match this filter'), findsOneWidget);
    });

    testWidgets('counts one paper in the singular', (tester) async {
      await pumpList(
        tester,
        documents: (_) => jsonResponse(pageJson(const [1], total: 1)),
      );
      await settle(tester);

      expect(find.text('1 paper in force'), findsOneWidget);
    });
  });

  group('the toolbar', () {
    testWidgets('every control it offers is a query parameter', (tester) async {
      final container = await pumpList(tester);
      await settle(tester);

      container.read(documentQueryProvider.notifier)
        ..setDocumentType(DocumentType.taxToken)
        ..setExpiryStatus(DocumentExpiryStatus.expiringSoon)
        ..setVehicle(4);
      await settle(tester);

      expect(listQueries().last['documentType'], 'TAX_TOKEN');
      expect(listQueries().last['expiryStatus'], 'EXPIRING_SOON');
      expect(listQueries().last['vehicleId'], 4);
    });

    testWidgets('the sort offers the fields the backend reports, and nothing '
        'else', (tester) async {
      await pumpList(tester);
      await settle(tester);

      await tester.tap(find.text('Sort: Expiry date'));
      await tester.pumpAndSettle();

      expect(find.text('Vehicle'), findsOneWidget);
      expect(find.text('File size'), findsOneWidget);
      // Reported but unworded here: offered under the server's own name.
      expect(find.text('unheardOf'), findsOneWidget);
      // Sortable on the backend, but not in this meta response.
      expect(find.text('Issue date'), findsNothing);
    });

    testWidgets('the default order is the backend\'s: soonest to lapse first',
        (tester) async {
      await pumpList(tester);
      await settle(tester);

      // Nothing is sent until the reader chooses an order, and the control
      // shows the server's default rather than a guess.
      expect(listQueries().first.containsKey('sortBy'), isFalse);
      expect(find.text('Sort: Expiry date'), findsOneWidget);
      expect(find.byIcon(LucideIcons.arrowUp), findsOneWidget);
    });

    testWidgets('choosing a field sorts on the server', (tester) async {
      await pumpList(tester);
      await settle(tester);

      await tester.tap(find.text('Sort: Expiry date'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Vehicle'));
      await settle(tester);

      expect(listQueries().last['sortBy'], 'vehicleNumber');
      expect(listQueries().last['sortDir'], 'asc');
    });

    testWidgets('the archive is a different list, not a filter', (
      tester,
    ) async {
      final container = await pumpList(tester);
      await settle(tester);

      await tester.tap(find.text('Show archive'));
      await settle(tester);

      expect(listQueries().last['archived'], true);
      // And it is not counted among the filters narrowing the list.
      expect(container.read(documentQueryProvider).isNarrowed, isFalse);
      expect(find.text('Show papers in force'), findsOneWidget);
    });

    testWidgets('clearing the filters keeps the archive open', (tester) async {
      final container = await pumpList(tester);
      await settle(tester);

      await tester.tap(find.text('Show archive'));
      await settle(tester);
      container
          .read(documentQueryProvider.notifier)
          .setDocumentType(DocumentType.insurance);
      await settle(tester);

      await tester.tap(find.text('Clear 1 filter'));
      await settle(tester);

      final query = container.read(documentQueryProvider);
      expect(query.documentType, isNull);
      expect(query.archived, isTrue);
    });

    testWidgets('a list narrowed to one vehicle offers the way back out', (
      tester,
    ) async {
      final container = await pumpList(tester);
      await settle(tester);

      container.read(documentQueryProvider.notifier).setVehicle(4);
      await settle(tester);

      expect(find.text('All vehicles'), findsOneWidget);

      await tester.tap(find.text('All vehicles'));
      await settle(tester);

      expect(container.read(documentQueryProvider).vehicleId, isNull);
    });
  });

  group('when there is nothing to show', () {
    testWidgets('an empty fleet office invites a first paper', (tester) async {
      await pumpList(tester, documents: (_) => jsonResponse(pageJson(const [])));
      await settle(tester);

      expect(find.byType(EmptyState), findsOneWidget);
      expect(find.text('No papers yet'), findsOneWidget);
    });

    testWidgets('an empty archive says what would put something in it', (
      tester,
    ) async {
      final container = await pumpList(
        tester,
        documents: (options) => jsonResponse(
          pageJson(
            options.queryParameters['archived'] == true
                ? const []
                : const [1, 2],
          ),
        ),
      );
      await settle(tester);

      container.read(documentQueryProvider.notifier).setArchived(true);
      await settle(tester);

      expect(find.text('The archive is empty'), findsOneWidget);
      // Twice: the toolbar's switch, and the empty state's own way back.
      expect(find.text('Show papers in force'), findsNWidgets(2));

      await tester.tap(find.text('Show papers in force').last);
      await settle(tester);

      expect(find.byType(DocumentRow), findsNWidgets(2));
    });

    testWidgets('a filter that matches nothing points at the archive', (
      tester,
    ) async {
      final container = await pumpList(
        tester,
        documents: (options) => jsonResponse(
          pageJson(
            options.queryParameters.containsKey('expiryStatus')
                ? const []
                : const [1, 2],
          ),
        ),
      );
      await settle(tester);

      container
          .read(documentQueryProvider.notifier)
          .setExpiryStatus(DocumentExpiryStatus.expired);
      await settle(tester);

      expect(find.text('No paper matches'), findsOneWidget);
      expect(
        find.textContaining('has been renewed is in the archive'),
        findsOneWidget,
      );

      await tester.tap(find.text('Clear filters'));
      await settle(tester);

      expect(find.byType(DocumentRow), findsNWidgets(2));
    });
  });

  group('when the list cannot be loaded', () {
    testWidgets("it says the server's own sentence, and offers a retry", (
      tester,
    ) async {
      var attempts = 0;
      await pumpList(
        tester,
        documents: (_) {
          attempts++;
          if (attempts == 1) {
            return jsonResponse(
              '{"status":500,"error":"Internal Server Error",'
              '"message":"The papers could not be read"}',
              statusCode: 500,
            );
          }
          return jsonResponse(pageJson(const [1, 2]));
        },
      );
      await settle(tester);

      expect(find.byType(ErrorView), findsOneWidget);
      expect(find.text('The papers could not be read'), findsOneWidget);

      await tester.tap(find.text('Try again'));
      await settle(tester);

      expect(find.byType(DocumentRow), findsNWidgets(2));
    });
  });

  group('paging', () {
    testWidgets('a short list has no tail at all', (tester) async {
      await pumpList(tester);
      await settle(tester);

      expect(find.text('Load more'), findsNothing);
      expect(find.byType(DocumentRow), findsNWidgets(3));
    });

    testWidgets('more rows are asked for by page, and appended', (
      tester,
    ) async {
      await pumpList(
        tester,
        documents: (options) {
          final page = options.queryParameters['page'] as int;
          return jsonResponse(
            page == 0
                ? pageJson(const [1, 2, 3], hasNext: true, total: 5)
                : pageJson(const [4, 5], total: 5),
          );
        },
      );
      await settle(tester);

      await tester.tap(find.text('Load more'));
      await settle(tester);

      expect(listQueries().last['page'], 1);
      expect(find.byType(DocumentRow), findsNWidgets(5));
    });

    testWidgets('a failed next page keeps the rows already read', (
      tester,
    ) async {
      await pumpList(
        tester,
        documents: (options) {
          if (options.queryParameters['page'] == 1) {
            return jsonResponse(
              '{"status":503,"error":"Service Unavailable",'
              '"message":"The next page could not be read"}',
              statusCode: 503,
            );
          }
          return jsonResponse(pageJson(const [1, 2, 3], hasNext: true, total: 9));
        },
      );
      await settle(tester);

      await tester.tap(find.text('Load more'));
      await settle(tester);

      expect(find.byType(DocumentRow), findsNWidgets(3));
      expect(find.text('The next page could not be read'), findsOneWidget);
    });
  });

  group('adding a paper', () {
    testWidgets('starts by asking which vehicle it belongs to', (tester) async {
      await pumpList(tester);
      await settle(tester);

      await tester.tap(find.text('Add paper'));
      await settle(tester);

      // A paper has no fleet-wide home: the backend files it against one
      // vehicle, so the first question is which.
      expect(find.text('Which vehicle is this paper for?'), findsOneWidget);
    });
  });

  testWidgets('the whole screen fits a phone', (tester) async {
    await pumpList(tester, size: const Size(390, 844));
    await settle(tester);

    expect(tester.takeException(), isNull);
    expect(find.byType(DocumentRow), findsNWidgets(3));
  });
}

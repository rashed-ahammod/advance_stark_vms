import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:stark_vms_app/models/expiry_status.dart';
import 'package:stark_vms_app/models/vehicle_document.dart';
import 'package:stark_vms_app/widgets/document_row.dart';

import 'harness.dart';

VehicleDocument document({
  DocumentType type = DocumentType.insurance,
  String vehicle = 'DHAKA METRO GA 11-1234',
  String? number = 'INS-2027-5566',
  DateTime? expiry,
  DocumentExpiryStatus status = DocumentExpiryStatus.valid,
  int? daysLeft = 200,
  String? fileName = 'insurance-2027.pdf',
  int? fileSize = 184320,
  bool archived = false,
}) {
  return VehicleDocument(
    id: 1,
    vehicleId: 4,
    vehicleNumber: vehicle,
    documentType: type,
    documentNumber: number,
    expiryDate: expiry ?? DateTime(2027, 6, 30),
    expiryStatus: status,
    daysUntilExpiry: daysLeft,
    fileName: fileName,
    fileSize: fileSize,
    archived: archived,
  );
}

void main() {
  tearDown(() {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.resetPhysicalSize();
    view.resetDevicePixelRatio();
  });

  Future<void> pumpRow(
    WidgetTester tester,
    VehicleDocument subject, {
    Size size = const Size(1200, 800),
    VoidCallback? onActions,
    bool showVehicle = true,
  }) async {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = size;
    view.devicePixelRatio = 1;

    await tester.pumpWidget(
      wrapped(
        DocumentRow(
          document: subject,
          onActions: onActions,
          showVehicle: showVehicle,
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('the kind leads, with the vehicle, the number and the date under '
      'it', (tester) async {
    await pumpRow(tester, document());

    expect(find.text('Insurance'), findsOneWidget);
    expect(
      find.text('DHAKA METRO GA 11-1234 · INS-2027-5566 · to 30 Jun 2027'),
      findsOneWidget,
    );
  });

  testWidgets('a paper with no number of its own leaves it out', (
    tester,
  ) async {
    await pumpRow(tester, document(number: null));

    expect(
      find.text('DHAKA METRO GA 11-1234 · to 30 Jun 2027'),
      findsOneWidget,
    );
  });

  testWidgets('on a vehicle\'s own page the vehicle is not repeated', (
    tester,
  ) async {
    await pumpRow(tester, document(), showVehicle: false);

    expect(find.text('INS-2027-5566 · to 30 Jun 2027'), findsOneWidget);
  });

  testWidgets('the file is named with what it weighs, in the server\'s units',
      (tester) async {
    await pumpRow(tester, document());

    // 184,320 bytes is 184.32 KB decimal, which is how the server names its
    // own limit; printing 180 KiB beside a "5 MB limit" would not add up.
    expect(find.text('insurance-2027.pdf · 184.32 KB'), findsOneWidget);
  });

  testWidgets('the countdown is the backend\'s, in words', (tester) async {
    await pumpRow(
      tester,
      document(status: DocumentExpiryStatus.expiringSoon, daysLeft: 9),
    );

    expect(find.text('In 9 days'), findsOneWidget);
  });

  testWidgets('a lapsed paper says how late it is', (tester) async {
    await pumpRow(
      tester,
      document(status: DocumentExpiryStatus.expired, daysLeft: -45),
    );

    expect(find.text('45 days overdue'), findsOneWidget);
  });

  testWidgets('a paper with no expiry date says that, not "valid"', (
    tester,
  ) async {
    await pumpRow(
      tester,
      document(status: DocumentExpiryStatus.noExpiry, daysLeft: null),
    );

    expect(find.text('No expiry'), findsOneWidget);
  });

  testWidgets('a renewed paper is marked, and keeps its real expiry state', (
    tester,
  ) async {
    await pumpRow(
      tester,
      document(
        status: DocumentExpiryStatus.expired,
        daysLeft: -400,
        archived: true,
      ),
    );

    // It did lapse, and saying otherwise would be a lie; the mark beside it is
    // what stops it reading as something still to deal with.
    expect(find.text('400 days overdue'), findsOneWidget);
    expect(find.text('Renewed'), findsOneWidget);
  });

  testWidgets('a paper in force carries no renewed mark', (tester) async {
    await pumpRow(tester, document());

    expect(find.text('Renewed'), findsNothing);
  });

  testWidgets('the actions button names the paper it acts on', (tester) async {
    var tapped = false;
    await pumpRow(tester, document(), onActions: () => tapped = true);

    final icon = tester.widget<Icon>(
      find.byIcon(LucideIcons.ellipsisVertical),
    );
    expect(
      icon.semanticLabel,
      'Actions for the insurance of DHAKA METRO GA 11-1234',
    );

    await tester.tap(find.byIcon(LucideIcons.ellipsisVertical));
    expect(tapped, isTrue);
  });

  testWidgets('each kind of paper has its own icon', (tester) async {
    final seen = <IconData>{};
    for (final type in DocumentType.values) {
      await pumpRow(tester, document(type: type));
      expect(find.text(type.label), findsOneWidget);
      // One icon per kind, so the list is readable at a glance.
      final icons = tester
          .widgetList<Icon>(find.byType(Icon))
          .map((icon) => icon.icon!)
          .toSet();
      seen.addAll(icons);
    }
    // Six kinds, each with an icon of its own, plus the paperclip they share.
    expect(seen.length, greaterThanOrEqualTo(DocumentType.values.length));
  });

  testWidgets('it fits a phone without overflowing', (tester) async {
    await pumpRow(
      tester,
      document(
        vehicle: 'DHAKA METRO GA 11-998877',
        number: 'INSURANCE-2027-00998877665544',
        fileName: 'a-very-long-scan-name-for-the-insurance-paper.pdf',
        status: DocumentExpiryStatus.expired,
        daysLeft: -120,
        archived: true,
      ),
      size: const Size(390, 844),
      onActions: () {},
    );

    expect(tester.takeException(), isNull);
    expect(find.text('120 days overdue'), findsOneWidget);
    expect(find.text('Renewed'), findsOneWidget);
  });

  testWidgets('it reads the same in the dark', (tester) async {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(1200, 800);
    view.devicePixelRatio = 1;

    await tester.pumpWidget(
      wrapped(
        DocumentRow(document: document(type: DocumentType.routePermit)),
        brightness: Brightness.dark,
      ),
    );
    await tester.pump();

    expect(find.text('Route permit'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

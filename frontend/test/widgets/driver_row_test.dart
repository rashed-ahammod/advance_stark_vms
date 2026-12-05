import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:stark_vms_app/models/driver.dart';
import 'package:stark_vms_app/models/expiry_status.dart';
import 'package:stark_vms_app/widgets/countdown_badge.dart';
import 'package:stark_vms_app/widgets/driver_row.dart';

import 'harness.dart';

Driver driver({
  String name = 'Rahim Uddin',
  String phone = '01710000000',
  String licence = 'DL-1122334455',
  DocumentExpiryStatus? expiryStatus = DocumentExpiryStatus.valid,
  int? daysLeft = 300,
  DriverStatus status = DriverStatus.active,
}) {
  return Driver(
    id: 1,
    fullName: name,
    phone: phone,
    licenceNumber: licence,
    licenceExpiryStatus: expiryStatus,
    daysUntilLicenceExpiry: daysLeft,
    status: status,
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
    Driver subject, {
    Size size = const Size(1200, 800),
    VoidCallback? onActions,
  }) async {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = size;
    view.devicePixelRatio = 1;

    await tester.pumpWidget(
      wrapped(DriverRow(driver: subject, onActions: onActions)),
    );
    await tester.pump();
  }

  testWidgets('the name leads, with the phone under it and the licence beside',
      (tester) async {
    await pumpRow(tester, driver());

    expect(find.text('Rahim Uddin'), findsOneWidget);
    expect(find.text('01710000000'), findsOneWidget);
    expect(find.text('DL-1122334455'), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);
  });

  testWidgets('the licence countdown is the backend\'s, in words', (
    tester,
  ) async {
    await pumpRow(
      tester,
      driver(expiryStatus: DocumentExpiryStatus.expiringSoon, daysLeft: 12),
    );

    expect(find.text('In 12 days'), findsOneWidget);
  });

  testWidgets('a lapsed licence says how late it is', (tester) async {
    await pumpRow(
      tester,
      driver(expiryStatus: DocumentExpiryStatus.expired, daysLeft: -9),
    );

    expect(find.text('9 days overdue'), findsOneWidget);
  });

  testWidgets('a driver with no expiry date on file carries no countdown', (
    tester,
  ) async {
    await pumpRow(tester, driver(expiryStatus: null, daysLeft: null));

    // A badge reading "no expiry" beside one reading "expired" would flatten
    // the difference between a missing date and a good one.
    expect(find.byType(CountdownBadge), findsNothing);
  });

  testWidgets('the status is a word, never colour alone', (tester) async {
    await pumpRow(tester, driver(status: DriverStatus.suspended));

    expect(find.text('Suspended'), findsOneWidget);
  });

  testWidgets('the actions button names the driver it acts on', (tester) async {
    var tapped = false;
    await pumpRow(tester, driver(), onActions: () => tapped = true);

    final icon = tester.widget<Icon>(
      find.byIcon(LucideIcons.ellipsisVertical),
    );
    expect(icon.semanticLabel, 'Actions for Rahim Uddin');

    await tester.tap(find.byIcon(LucideIcons.ellipsisVertical));
    expect(tapped, isTrue);
  });

  testWidgets('the row has no actions button when there is nothing to do', (
    tester,
  ) async {
    await pumpRow(tester, driver());

    expect(find.byIcon(LucideIcons.ellipsisVertical), findsNothing);
  });

  testWidgets('it fits a phone without overflowing', (tester) async {
    await pumpRow(
      tester,
      driver(
        name: 'Mohammad Abdur Rahman Chowdhury Mollah',
        licence: 'DHAKA-METRO-DL-998877665544',
        expiryStatus: DocumentExpiryStatus.expired,
        daysLeft: -120,
      ),
      size: const Size(390, 844),
      onActions: () {},
    );

    expect(tester.takeException(), isNull);
    expect(find.text('120 days overdue'), findsOneWidget);
  });

  testWidgets('it reads the same in the dark', (tester) async {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(1200, 800);
    view.devicePixelRatio = 1;

    await tester.pumpWidget(
      wrapped(
        DriverRow(driver: driver(status: DriverStatus.onLeave)),
        brightness: Brightness.dark,
      ),
    );
    await tester.pump();

    expect(find.text('Rahim Uddin'), findsOneWidget);
    expect(find.text('On leave'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:stark_vms_app/models/maintenance_record.dart';
import 'package:stark_vms_app/widgets/maintenance_row.dart';

import 'harness.dart';

MaintenanceRecord record({
  MaintenanceType type = MaintenanceType.oilChange,
  String? vehicle = 'DHAKA METRO GA 11-1234',
  DateTime? serviceDate,
  double? cost = 4500,
  String? workshop = 'Rahman Motors',
  int? odometer = 84000,
  DateTime? nextServiceDate,
}) {
  return MaintenanceRecord(
    id: 1,
    vehicleId: 4,
    vehicleNumber: vehicle,
    serviceDate: serviceDate ?? DateTime(2026, 11, 20),
    maintenanceType: type,
    cost: cost,
    workshopName: workshop,
    odometerReading: odometer,
    nextServiceDate: nextServiceDate,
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
    MaintenanceRecord subject, {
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
        MaintenanceRow(
          record: subject,
          onActions: onActions,
          showVehicle: showVehicle,
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('the work leads, with the day, the vehicle and the odometer '
      'under it', (tester) async {
    await pumpRow(tester, record());

    expect(find.text('Oil change'), findsOneWidget);
    expect(
      find.text('20 Nov 2026 · DHAKA METRO GA 11-1234 · 84,000 km'),
      findsOneWidget,
    );
  });

  testWidgets('on a vehicle\'s own page the vehicle is not repeated', (
    tester,
  ) async {
    await pumpRow(tester, record(), showVehicle: false);

    expect(find.text('20 Nov 2026 · 84,000 km'), findsOneWidget);
  });

  testWidgets('a service with no odometer reading leaves it out', (
    tester,
  ) async {
    await pumpRow(tester, record(odometer: null));

    expect(find.text('20 Nov 2026 · DHAKA METRO GA 11-1234'), findsOneWidget);
  });

  testWidgets('the cost carries no currency symbol', (tester) async {
    await pumpRow(tester, record(cost: 18500));

    // The backend names no currency anywhere, so printing one would be the
    // client claiming something it was never told.
    expect(find.text('18,500'), findsOneWidget);
    expect(find.textContaining('৳'), findsNothing);
    expect(find.textContaining(r'$'), findsNothing);
    expect(find.textContaining('BDT'), findsNothing);
  });

  testWidgets('a service with no cost recorded shows a dash, not a zero', (
    tester,
  ) async {
    await pumpRow(tester, record(cost: null));

    // Zero would be a figure somebody entered; this one was left empty.
    expect(find.text('-'), findsOneWidget);
    expect(find.text('0'), findsNothing);
  });

  testWidgets('the workshop is named, or said to be missing', (tester) async {
    await pumpRow(tester, record());
    expect(find.text('Rahman Motors'), findsOneWidget);

    await pumpRow(tester, record(workshop: null));
    expect(find.text('No workshop recorded'), findsOneWidget);
  });

  testWidgets('the next service is a date, with no verdict on it', (
    tester,
  ) async {
    await pumpRow(
      tester,
      record(nextServiceDate: DateTime(2027, 2, 20)),
    );

    expect(find.text('Next: 20 Feb 2027'), findsOneWidget);
  });

  testWidgets('a plan in the past is still only a date, because a later '
      'service may have replaced it', (tester) async {
    await pumpRow(
      tester,
      record(
        serviceDate: DateTime(2024, 1, 10),
        nextServiceDate: DateTime(2024, 4, 10),
      ),
    );

    // Whether a service is due is a fact about the vehicle's newest record,
    // and this row cannot know whether it is that one.
    expect(find.text('Next: 10 Apr 2024'), findsOneWidget);
    expect(find.textContaining('overdue'), findsNothing);
    expect(find.textContaining('due'), findsNothing);
  });

  testWidgets('a service with no plan says so', (tester) async {
    await pumpRow(tester, record());

    expect(find.text('No next service planned'), findsOneWidget);
  });

  testWidgets('the actions button names the service it acts on', (
    tester,
  ) async {
    var tapped = false;
    await pumpRow(tester, record(), onActions: () => tapped = true);

    final icon = tester.widget<Icon>(
      find.byIcon(LucideIcons.ellipsisVertical),
    );
    expect(icon.semanticLabel, 'Actions for the oil change on 20 Nov 2026');

    await tester.tap(find.byIcon(LucideIcons.ellipsisVertical));
    expect(tapped, isTrue);
  });

  testWidgets('every kind of work renders, and the common ones differ', (
    tester,
  ) async {
    final icons = <MaintenanceType, IconData>{};
    for (final type in MaintenanceType.values) {
      await pumpRow(tester, record(type: type));
      expect(find.text(type.label), findsOneWidget);
      icons[type] = tester
          .widgetList<Icon>(find.byType(Icon))
          .first
          .icon!;
    }

    // Oil, tyres and brakes are the three a reader scans for most, so they
    // must not share a glyph.
    expect(
      {
        icons[MaintenanceType.oilChange],
        icons[MaintenanceType.tyreChange],
        icons[MaintenanceType.brakeService],
      },
      hasLength(3),
    );
  });

  testWidgets('it fits a phone without overflowing', (tester) async {
    await pumpRow(
      tester,
      record(
        vehicle: 'DHAKA METRO GA 11-998877',
        workshop: 'Rahman Motors & Engineering Works, Tejgaon Industrial Area',
        cost: 1850000,
        odometer: 284000,
        nextServiceDate: DateTime(2027, 2, 20),
      ),
      size: const Size(390, 844),
      onActions: () {},
    );

    expect(tester.takeException(), isNull);
    expect(find.text('1,850,000'), findsOneWidget);
  });

  testWidgets('it reads the same in the dark', (tester) async {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(1200, 800);
    view.devicePixelRatio = 1;

    await tester.pumpWidget(
      wrapped(
        MaintenanceRow(record: record(type: MaintenanceType.accidentRepair)),
        brightness: Brightness.dark,
      ),
    );
    await tester.pump();

    expect(find.text('Accident repair'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

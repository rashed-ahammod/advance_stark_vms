import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:stark_vms_app/models/vehicle.dart';
import 'package:stark_vms_app/widgets/vehicle_row.dart';

import 'harness.dart';

Vehicle vehicle({
  String number = 'DHAKA METRO GA 11-1234',
  VehicleType type = VehicleType.microbus,
  String brand = 'Toyota',
  String model = 'Hiace',
  int? year = 2019,
  FuelType? fuel = FuelType.diesel,
  int? odometer = 84000,
  int? driverId,
  String? driverName,
  VehicleStatus status = VehicleStatus.available,
}) {
  return Vehicle(
    id: 1,
    vehicleNumber: number,
    vehicleType: type,
    brand: brand,
    model: model,
    manufacturingYear: year,
    fuelType: fuel,
    currentOdometer: odometer,
    driverId: driverId,
    driverName: driverName,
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
    Vehicle subject, {
    Size size = const Size(1200, 800),
    VoidCallback? onActions,
  }) async {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = size;
    view.devicePixelRatio = 1;

    await tester.pumpWidget(
      wrapped(VehicleRow(vehicle: subject, onActions: onActions)),
    );
    await tester.pump();
  }

  testWidgets('the number leads, with the rest of the description under it', (
    tester,
  ) async {
    await pumpRow(tester, vehicle());

    expect(find.text('DHAKA METRO GA 11-1234'), findsOneWidget);
    // One line, in the order a reader scans: what it is, then what kind, then
    // how old, then what it burns.
    expect(find.text('Toyota Hiace · Microbus · 2019 · Diesel'), findsOneWidget);
  });

  testWidgets('a missing year or fuel is absent, not a dash', (tester) async {
    await pumpRow(tester, vehicle(year: null, fuel: null));

    expect(find.text('Toyota Hiace · Microbus'), findsOneWidget);
  });

  testWidgets('an unassigned vehicle says so plainly', (tester) async {
    await pumpRow(tester, vehicle());

    expect(find.text('No driver'), findsOneWidget);
  });

  testWidgets('a formally assigned driver is named', (tester) async {
    await pumpRow(tester, vehicle(driverId: 7, driverName: 'Rahim Uddin'));

    expect(find.text('Rahim Uddin'), findsOneWidget);
  });

  testWidgets('a contact name is marked as one, not passed off as a driver', (
    tester,
  ) async {
    // The backend keeps these fields as free text for a vehicle with nobody
    // formally assigned, and the difference matters: a contact holds no spell
    // in the history and no licence has been checked.
    await pumpRow(tester, vehicle(driverName: 'Site office'));

    expect(find.text('Site office (contact)'), findsOneWidget);
  });

  testWidgets('a missing odometer reading is a dash, not a zero', (
    tester,
  ) async {
    await pumpRow(tester, vehicle(odometer: null));

    // Zero kilometres is a reading; no reading is not.
    expect(find.text('84,000 km'), findsNothing);
    expect(find.text('-'), findsOneWidget);
  });

  testWidgets('the status is a word as well as a colour', (tester) async {
    await pumpRow(tester, vehicle(status: VehicleStatus.maintenance));

    expect(find.text('In maintenance'), findsOneWidget);
  });

  testWidgets('the actions button says which vehicle it belongs to', (
    tester,
  ) async {
    var pressed = 0;
    await pumpRow(tester, vehicle(), onActions: () => pressed++);

    final finder = find.bySemanticsLabel(
      'Actions for DHAKA METRO GA 11-1234',
    );
    expect(finder, findsOneWidget);

    await tester.tap(find.byIcon(LucideIcons.ellipsisVertical));
    expect(pressed, 1);
  });

  testWidgets('with nothing to show in the actions, no button is drawn', (
    tester,
  ) async {
    await pumpRow(tester, vehicle());

    expect(find.byIcon(LucideIcons.ellipsisVertical), findsNothing);
  });

  testWidgets('it fits a phone', (tester) async {
    await pumpRow(
      tester,
      vehicle(driverId: 7, driverName: 'Rahim Uddin'),
      size: const Size(390, 844),
      onActions: () {},
    );

    // Four columns in 390 points is how a row overflows; on a phone the
    // details stack instead.
    expect(tester.takeException(), isNull);
    expect(find.text('Rahim Uddin'), findsOneWidget);
    expect(find.text('Available'), findsOneWidget);
  });

  testWidgets('a long number and a long driver name still fit', (tester) async {
    await pumpRow(
      tester,
      vehicle(
        number: 'CHATTOGRAM METRO TA 99-9999',
        brand: 'Mitsubishi',
        model: 'Rosa Deluxe Long Wheelbase',
        driverId: 7,
        driverName: 'Mohammad Abdur Rahman Chowdhury',
      ),
      size: const Size(390, 844),
      onActions: () {},
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('every kind of vehicle has an icon of its own', (tester) async {
    final icons = {for (final type in VehicleType.values) type.icon};

    // Shape is what tells the types apart in a list; a shared icon would make
    // two of them look like the same thing.
    expect(icons, hasLength(VehicleType.values.length));
  });
}

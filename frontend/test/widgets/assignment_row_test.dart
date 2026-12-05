import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stark_vms_app/models/driver_assignment.dart';
import 'package:stark_vms_app/widgets/assignment_row.dart';

import 'harness.dart';

DriverAssignment spell({
  int? driverId = 7,
  String driverName = 'Rahim Uddin',
  String vehicle = 'DHAKA METRO GA 11-1234',
  DateTime? assignedAt,
  DateTime? releasedAt,
  int days = 20,
}) {
  final taken = assignedAt ?? DateTime(2026, 11, 1, 9);
  return DriverAssignment(
    id: 1,
    vehicleId: 4,
    vehicleNumber: vehicle,
    driverId: driverId,
    driverName: driverName,
    assignedAt: taken,
    releasedAt: releasedAt,
    active: releasedAt == null,
    days: days,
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
    DriverAssignment subject, {
    Size size = const Size(1200, 800),
    bool showVehicle = true,
    bool showDriver = true,
    Brightness brightness = Brightness.light,
  }) async {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = size;
    view.devicePixelRatio = 1;

    await tester.pumpWidget(
      wrapped(
        AssignmentRow(
          spell: subject,
          showVehicle: showVehicle,
          showDriver: showDriver,
        ),
        brightness: brightness,
      ),
    );
    await tester.pump();
  }

  testWidgets('a finished spell reads as a window with two ends', (
    tester,
  ) async {
    await pumpRow(
      tester,
      spell(releasedAt: DateTime(2026, 11, 21, 17)),
    );

    expect(find.text('Rahim Uddin'), findsOneWidget);
    expect(find.text('1 Nov 2026 - 21 Nov 2026'), findsOneWidget);
    expect(find.text('DHAKA METRO GA 11-1234'), findsOneWidget);
  });

  testWidgets('an open spell is given no end date, and no "today" standing in '
      'for one', (tester) async {
    await pumpRow(tester, spell(days: 12));

    expect(find.text('Since 1 Nov 2026'), findsOneWidget);
    expect(find.textContaining(' - '), findsNothing);
    expect(find.text('Driving now'), findsOneWidget);
  });

  testWidgets('the tense says whether it is still running', (tester) async {
    await pumpRow(tester, spell(days: 12));
    expect(find.text('for 12 days'), findsOneWidget);

    await pumpRow(
      tester,
      spell(releasedAt: DateTime(2026, 11, 21, 17), days: 20),
    );
    expect(find.text('20 days'), findsOneWidget);
    expect(find.text('for 20 days'), findsNothing);
  });

  testWidgets('one day is counted in the singular', (tester) async {
    await pumpRow(
      tester,
      spell(releasedAt: DateTime(2026, 11, 2, 9), days: 1),
    );

    expect(find.text('1 day'), findsOneWidget);
  });

  testWidgets('a spell of nought days is said as nought, not left blank', (
    tester,
  ) async {
    // Taken and handed back the same day: the backend counts the whole days
    // between, which is none.
    await pumpRow(
      tester,
      spell(releasedAt: DateTime(2026, 11, 1, 17), days: 0),
    );

    expect(find.text('0 days'), findsOneWidget);
  });

  testWidgets('a finished spell is marked handed back, not left unmarked', (
    tester,
  ) async {
    await pumpRow(tester, spell(releasedAt: DateTime(2026, 11, 21, 17)));

    expect(find.text('Handed back'), findsOneWidget);
    expect(find.text('Driving now'), findsNothing);
  });

  testWidgets('on a vehicle\'s own page the vehicle is not repeated', (
    tester,
  ) async {
    await pumpRow(tester, spell(), showVehicle: false);

    expect(find.text('Rahim Uddin'), findsOneWidget);
    expect(find.text('DHAKA METRO GA 11-1234'), findsNothing);
  });

  testWidgets('on a driver\'s own page the vehicle leads instead', (
    tester,
  ) async {
    await pumpRow(tester, spell(), showDriver: false);

    expect(find.text('DHAKA METRO GA 11-1234'), findsOneWidget);
    // The name is not repeated under the heading that already carries it.
    expect(find.text('Rahim Uddin'), findsNothing);
  });

  testWidgets('a deleted driver\'s spell still names them', (tester) async {
    // The name was copied onto the spell when it opened, which is the whole
    // reason the history survives the driver record.
    await pumpRow(
      tester,
      spell(driverId: null, driverName: 'Karim Mia'),
    );

    expect(find.text('Karim Mia'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a screen reader is given the whole spell in one sentence '
      'first', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpRow(tester, spell(releasedAt: DateTime(2026, 11, 21, 17)));

    // The card's own sentence leads the node. The parts it is made of follow,
    // because the card keeps its children's semantics so that a button inside
    // one stays reachable - the same trade every row in the app makes.
    expect(
      tester.getSemantics(find.byType(AssignmentRow)).label,
      startsWith(
        'Rahim Uddin, DHAKA METRO GA 11-1234, '
        '1 Nov 2026 - 21 Nov 2026, handed back',
      ),
    );
    handle.dispose();
  });

  testWidgets('it fits a phone', (tester) async {
    await pumpRow(tester, spell(), size: const Size(390, 844));

    expect(tester.takeException(), isNull);
    expect(find.text('Rahim Uddin'), findsOneWidget);
    expect(find.text('Driving now'), findsOneWidget);
  });

  testWidgets('a long vehicle number and a long name both fit a phone', (
    tester,
  ) async {
    await pumpRow(
      tester,
      spell(
        driverName: 'Mohammad Abdur Rahman Chowdhury',
        vehicle: 'DHAKA METRO GA 11-123456',
        releasedAt: DateTime(2026, 11, 21, 17),
      ),
      size: const Size(390, 844),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('it reads in the dark palette too', (tester) async {
    await pumpRow(tester, spell(), brightness: Brightness.dark);

    expect(tester.takeException(), isNull);
    expect(find.text('Driving now'), findsOneWidget);
  });
}

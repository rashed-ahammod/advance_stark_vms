import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stark_vms_app/models/fleet_alert.dart';
import 'package:stark_vms_app/widgets/alert_row.dart';

import 'harness.dart';

FleetAlert alert({
  AlertType type = AlertType.documentExpired,
  AlertSeverity severity = AlertSeverity.critical,
  String? vehicleNumber = 'DHAKA-METRO-GA-11-2233',
  String? driverName = 'Rahim Uddin',
  String? referenceType = 'INSURANCE',
  int daysRemaining = -4,
  DateTime? dueDate,
}) {
  return FleetAlert(
    type: type,
    severity: severity,
    vehicleNumber: vehicleNumber,
    driverName: driverName,
    referenceType: referenceType,
    daysRemaining: daysRemaining,
    dueDate: dueDate,
  );
}

void main() {
  group('the headline names the thing, not its category', () {
    test('a paper alert names the paper', () {
      // "Insurance expired" tells the reader where to go; "Document expired"
      // does not. The backend sends no message text at all - deliberately -
      // so this wording is the app's job.
      expect(alert().headlineText, 'Insurance expired');
      expect(
        alert(
          type: AlertType.documentExpiring,
          referenceType: 'FITNESS_CERTIFICATE',
        ).headlineText,
        'Fitness certificate expiring',
      );
    });

    test('a service alert names the service', () {
      expect(
        alert(
          type: AlertType.maintenanceOverdue,
          referenceType: 'AC_SERVICE',
        ).headlineText,
        'AC service overdue',
      );
      expect(
        alert(
          type: AlertType.maintenanceDue,
          referenceType: 'ROUTINE_SERVICE',
        ).headlineText,
        'Routine service due',
      );
    });

    test('a licence alert says licence, whatever the reference is', () {
      // A licence alert carries no reference type; the API documents that.
      expect(
        alert(type: AlertType.licenceExpired, referenceType: null).headlineText,
        'Driving licence expired',
      );
      expect(
        alert(type: AlertType.licenceExpiring, referenceType: null)
            .headlineText,
        'Driving licence expiring',
      );
    });

    test('a reference this app does not know falls back to a plain word', () {
      // A document type added to the backend after this build must not put
      // "NEW_PERMIT" in front of a reader.
      expect(
        alert(referenceType: 'SOMETHING_NEW').headlineText,
        'Paper expired',
      );
      expect(
        alert(
          type: AlertType.maintenanceOverdue,
          referenceType: 'SOMETHING_NEW',
        ).headlineText,
        'Service overdue',
      );
    });
  });

  group('the subject says whose it is', () {
    test('the vehicle and the driver, when there are both', () {
      expect(
        AlertRow.subject(alert()),
        'DHAKA-METRO-GA-11-2233 · Rahim Uddin',
      );
    });

    test('a licence alert for a driver holding no vehicle still reads', () {
      // The API returns no vehicle number in that case, which is why this is
      // built rather than assumed.
      expect(
        AlertRow.subject(
          alert(type: AlertType.licenceExpired, vehicleNumber: null),
        ),
        'Rahim Uddin',
      );
    });

    test('and with neither it says so rather than showing a gap', () {
      expect(
        AlertRow.subject(alert(vehicleNumber: null, driverName: null)),
        'Unassigned',
      );
    });
  });

  group('the timing', () {
    test('counts from the day the server worked out', () {
      expect(AlertRow.timing(alert(daysRemaining: -4)), 'overdue by 4 days');
      expect(AlertRow.timing(alert(daysRemaining: 0)), 'due today');
      expect(AlertRow.timing(alert(daysRemaining: 11)), 'due in 11 days');
    });

    test('and names the date when there is one', () {
      expect(
        AlertRow.timing(
          alert(daysRemaining: -4, dueDate: DateTime(2026, 12, 1)),
        ),
        'overdue by 4 days · 1 Dec 2026',
      );
    });
  });

  group('the row itself', () {
    testWidgets('carries the severity in words as well as in colour', (
      tester,
    ) async {
      await tester.pumpWidget(wrapped(AlertRow(alert: alert())));

      expect(find.text('Insurance expired'), findsOneWidget);
      expect(find.text('Critical'), findsOneWidget);
      expect(find.text('overdue by 4 days'), findsOneWidget);
    });

    testWidgets('a paper, a licence and a service each take their own icon', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrapped(
          Column(
            children: [
              AlertRow(alert: alert()),
              AlertRow(alert: alert(type: AlertType.licenceExpired)),
              AlertRow(alert: alert(type: AlertType.maintenanceOverdue)),
            ],
          ),
        ),
      );

      final icons = tester
          .widgetList<Icon>(find.byType(Icon))
          .map((icon) => icon.icon)
          .toSet();
      // Three distinct source icons, plus the chips' own.
      expect(icons.length, greaterThanOrEqualTo(4));
      expect(AlertRow.icon(AlertType.documentExpired),
          isNot(AlertRow.icon(AlertType.licenceExpired)));
      expect(AlertRow.icon(AlertType.maintenanceDue),
          isNot(AlertRow.icon(AlertType.documentExpiring)));
    });

    testWidgets('it is only a button when there is somewhere to go', (
      tester,
    ) async {
      await tester.pumpWidget(wrapped(AlertRow(alert: alert())));
      expect(find.byType(GestureDetector), findsNothing);

      await tester.pumpWidget(
        wrapped(AlertRow(alert: alert(), onTap: () {})),
      );
      expect(find.byType(GestureDetector), findsOneWidget);
    });
  });
}

extension on FleetAlert {
  String get headlineText => AlertRow.headline(this);
}

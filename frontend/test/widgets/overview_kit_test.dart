import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stark_vms_app/models/vehicle.dart';
import 'package:stark_vms_app/widgets/fact_grid.dart';
import 'package:stark_vms_app/widgets/vehicle_photo.dart';

import 'harness.dart';

/// A one-pixel PNG, so an image really decodes.
final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAFAAH/'
  'q842iQAAAABJRU5ErkJggg==',
);

void main() {
  group('a fact', () {
    testWidgets('that was never recorded shows a dash, not nothing', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrapped(
          const SizedBox(
            width: 600,
            child: FactGrid(
              facts: [Fact('Colour', null), Fact('Seats', '12')],
            ),
          ),
        ),
      );

      // A row that disappeared would leave a reader wondering whether they
      // had missed it; a dash says nobody has entered one.
      expect(find.text('Colour'), findsOneWidget);
      expect(find.text('-'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
    });

    testWidgets('a long value wraps instead of overflowing a phone', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrapped(
          const SizedBox(
            width: 342,
            child: FactGrid(
              facts: [
                Fact('Workshop', 'Mirpur Section 10 Auto Engineering Works'),
                Fact('Last service', 'Accident repair'),
                Fact('At odometer', '184,500 km'),
              ],
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
    });
  });

  group('the photo frame', () {
    Future<void> pumpPhoto(
      WidgetTester tester, {
      Uint8List? bytes,
      bool loading = false,
      bool failed = false,
    }) async {
      await tester.pumpWidget(
        wrapped(
          SizedBox(
            width: 420,
            child: VehiclePhoto(
              type: VehicleType.truck,
              bytes: bytes,
              loading: loading,
              failed: failed,
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('with no photo, shows the type rather than an empty box', (
      tester,
    ) async {
      await pumpPhoto(tester);

      expect(find.text('No photo'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('while loading, says so', (tester) async {
      await pumpPhoto(tester, loading: true);

      expect(find.text('Loading the photo'), findsOneWidget);
    });

    testWidgets('a failure is not the same fact as no photo', (tester) async {
      await pumpPhoto(tester, failed: true);

      // An empty frame would read as "this vehicle has no photo", which is a
      // different thing to say.
      expect(find.text('The photo could not be read'), findsOneWidget);
      expect(find.text('No photo'), findsNothing);
    });

    testWidgets('the bytes win over every other state', (tester) async {
      await pumpPhoto(tester, bytes: _png, loading: true, failed: true);

      expect(find.byType(Image), findsOneWidget);
      expect(find.text('No photo'), findsNothing);
      expect(find.text('The photo could not be read'), findsNothing);
    });
  });
}

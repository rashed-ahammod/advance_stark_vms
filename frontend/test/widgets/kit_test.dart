import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stark_vms_app/config/app_colors.dart';
import 'package:stark_vms_app/models/driver.dart';
import 'package:stark_vms_app/models/expiry_status.dart';
import 'package:stark_vms_app/models/vehicle.dart';
import 'package:stark_vms_app/repositories/api_exception.dart';
import 'package:stark_vms_app/widgets/app_avatar.dart';
import 'package:stark_vms_app/widgets/countdown_badge.dart';
import 'package:stark_vms_app/widgets/empty_state.dart';
import 'package:stark_vms_app/widgets/error_view.dart';
import 'package:stark_vms_app/widgets/share_meter.dart';
import 'package:stark_vms_app/widgets/stat_tile.dart';
import 'package:stark_vms_app/widgets/status_chip.dart';

import 'harness.dart';

void main() {
  group('a status chip never leaves the meaning to the colour', () {
    for (final brightness in Brightness.values) {
      testWidgets('${brightness.name}: it writes the state and draws an icon',
          (tester) async {
        await tester.pumpWidget(
          wrapped(
            StatusChip.vehicle(VehicleStatus.maintenance),
            brightness: brightness,
          ),
        );

        // The word the backend uses for the state, not a paraphrase.
        expect(find.text('In maintenance'), findsOneWidget);
        expect(find.byType(Icon), findsOneWidget);
      });
    }

    testWidgets('its text is the tone ink, so it is readable on the tint',
        (tester) async {
      await tester.pumpWidget(wrapped(StatusChip.expiry(DocumentExpiryStatus.expired)));

      final text = tester.widget<Text>(find.text('Expired'));
      expect(text.style!.color, AppPalette.light.tone(Tone.critical).onTint);
    });

    testWidgets('a driver chip uses the driver mapping', (tester) async {
      await tester.pumpWidget(wrapped(StatusChip.driver(DriverStatus.suspended)));

      final text = tester.widget<Text>(find.text('Suspended'));
      expect(text.style!.color, AppPalette.light.tone(Tone.critical).onTint);
    });

    testWidgets('a tone dot announces what it means', (tester) async {
      await tester.pumpWidget(
        wrapped(const ToneDot(tone: Tone.good, semanticLabel: 'Available')),
      );

      expect(
        tester.getSemantics(find.byType(ToneDot)).label,
        contains('Available'),
      );
    });
  });

  group('the share meter', () {
    const shares = [
      // Deliberately out of order, and with the dangerous pair adjacent.
      Share(tone: Tone.warning, label: 'In maintenance', value: 3),
      Share(tone: Tone.good, label: 'Available', value: 40),
      Share(tone: Tone.info, label: 'In use', value: 12),
    ];

    testWidgets('always shows its legend, with the counts', (tester) async {
      await tester.pumpWidget(wrapped(const ShareMeter(shares: shares)));
      await tester.pumpAndSettle();

      expect(find.text('Available'), findsOneWidget);
      expect(find.text('40'), findsOneWidget);
      expect(find.text('In maintenance'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
    });

    testWidgets('reorders the segments so green never touches amber',
        (tester) async {
      await tester.pumpWidget(
        wrapped(const SizedBox(width: 400, child: ShareMeter(shares: shares))),
      );
      await tester.pumpAndSettle();

      // The dots in the legend follow the drawn order, so reading them back
      // tells us what the bar did.
      final tones = tester
          .widgetList<ToneDot>(find.byType(ToneDot))
          .map((dot) => dot.tone)
          .toList();
      expect(tones, [Tone.good, Tone.info, Tone.warning]);
    });

    testWidgets('a share of one in four hundred is still visible',
        (tester) async {
      await tester.pumpWidget(
        wrapped(
          const SizedBox(
            width: 400,
            child: ShareMeter(
              shares: [
                Share(tone: Tone.good, label: 'Available', value: 399),
                Share(tone: Tone.critical, label: 'Expired papers', value: 1),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // One pixel of red would be the same as none. The thin share is held at
      // the floor instead, and the wide one gives up the room.
      final widths = tester
          .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))
          .map((box) => tester.getSize(find.byWidget(box)).width)
          .toList();
      expect(widths.last, greaterThanOrEqualTo(ShareMeter.minSegment));
      // And the bar still fits: the segments and the gap add up to the width.
      expect(widths.reduce((a, b) => a + b) + ShareMeter.gap, closeTo(400, 0.5));
    });

    testWidgets('an empty fleet shows a track rather than nothing',
        (tester) async {
      await tester.pumpWidget(
        wrapped(
          const SizedBox(
            width: 300,
            child: ShareMeter(
              shares: [Share(tone: Tone.good, label: 'Available', value: 0)],
            ),
          ),
        ),
      );

      expect(find.byType(ToneDot), findsNothing);
      expect(tester.getSize(find.byType(ShareMeter)).width, 300);
    });
  });

  group('a stat tile', () {
    testWidgets('counts up to the figure and lands on it', (tester) async {
      await tester.pumpWidget(
        wrapped(
          const SizedBox(
            width: 220,
            child: StatTile(label: 'Vehicles', value: 42),
          ),
        ),
      );

      // Mid-animation the figure is on its way, not already arrived.
      await tester.pump(const Duration(milliseconds: 60));
      expect(find.text('42'), findsNothing);

      await tester.pumpAndSettle();
      expect(find.text('42'), findsOneWidget);
    });

    testWidgets('a toned tile must say what the tone means', (tester) async {
      await tester.pumpWidget(
        wrapped(
          const SizedBox(
            width: 220,
            child: StatTile(
              label: 'Expired papers',
              value: 3,
              tone: Tone.critical,
              toneLabel: 'Renew now',
              animate: false,
            ),
          ),
        ),
      );

      expect(find.text('Renew now'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a tone with no label is a bug, and says so', (tester) async {
      await tester.pumpWidget(
        wrapped(
          const SizedBox(
            width: 220,
            child: StatTile(label: 'Expired', value: 3, tone: Tone.critical),
          ),
        ),
      );

      expect(tester.takeException(), isA<AssertionError>());
    });

    testWidgets('it reads out as one sentence', (tester) async {
      await tester.pumpWidget(
        wrapped(
          const SizedBox(
            width: 240,
            child: StatTile(
              label: 'Distance',
              value: 1280,
              unit: 'km',
              animate: false,
            ),
          ),
        ),
      );

      expect(
        tester.getSemantics(find.byType(StatTile)).label,
        contains('Distance: 1280 km'),
      );
    });
  });

  group('the countdown', () {
    test('says it the way a person would', () {
      String phrase(DocumentExpiryStatus status, int? days) =>
          CountdownBadge.phrase(status, days);

      expect(phrase(DocumentExpiryStatus.expiringSoon, 0), 'Expires today');
      expect(phrase(DocumentExpiryStatus.expiringSoon, 1), 'Tomorrow');
      expect(phrase(DocumentExpiryStatus.expiringSoon, 12), 'In 12 days');
      expect(phrase(DocumentExpiryStatus.expired, -1), 'Expired yesterday');
      expect(phrase(DocumentExpiryStatus.expired, -4), '4 days overdue');
      // No date is not a zero countdown.
      expect(phrase(DocumentExpiryStatus.noExpiry, null), 'No expiry');
      expect(phrase(DocumentExpiryStatus.valid, null), 'No expiry');
    });

    testWidgets('a valid paper stays in muted ink; a lapsed one does not',
        (tester) async {
      await tester.pumpWidget(
        wrapped(
          const Column(
            children: [
              CountdownText(status: DocumentExpiryStatus.valid, days: 200),
              CountdownText(status: DocumentExpiryStatus.expired, days: -4),
            ],
          ),
        ),
      );

      final valid = tester.widget<Text>(find.text('In 200 days'));
      final lapsed = tester.widget<Text>(find.text('4 days overdue'));
      expect(valid.style!.color, AppPalette.light.surfaces.inkMuted);
      expect(lapsed.style!.color, AppPalette.light.tone(Tone.critical).onTint);
    });
  });

  group('an avatar identifies without colouring', () {
    test('takes at most two initials', () {
      expect(AppAvatar.initialsOf('Rahim Uddin'), 'RU');
      expect(AppAvatar.initialsOf('Rahim'), 'R');
      expect(AppAvatar.initialsOf('  md  karim  mia '), 'MM');
      expect(AppAvatar.initialsOf(''), '-');
      // A Bengali name has no uppercase form; it must still not crash or
      // return an empty badge.
      expect(AppAvatar.initialsOf('রহিম উদ্দিন'), 'রউ');
    });

    testWidgets('its background is a surface, not a hashed hue',
        (tester) async {
      await tester.pumpWidget(wrapped(const AppAvatar(name: 'Rahim Uddin')));

      final box = tester.widget<DecoratedBox>(
        find.descendant(
          of: find.byType(AppAvatar),
          matching: find.byType(DecoratedBox),
        ).first,
      );
      final decoration = box.decoration as BoxDecoration;
      expect(decoration.color, AppPalette.light.surfaces.sunken);
      expect(find.text('RU'), findsOneWidget);
    });
  });

  group('the empty and error states', () {
    testWidgets('no matches is a different state to nothing yet',
        (tester) async {
      await tester.pumpWidget(wrapped(const EmptyState.noMatches()));
      expect(find.textContaining('filters'), findsWidgets);

      await tester.pumpWidget(
        wrapped(const EmptyState.nothingYet(subject: 'vehicles')),
      );
      expect(find.text('No vehicles yet'), findsOneWidget);
    });

    testWidgets('an error shows the backend sentence, verbatim',
        (tester) async {
      await tester.pumpWidget(
        wrapped(
          const ErrorView(
            failure: ApiException(
              message: 'This export would contain 12000 rows. Narrow the range.',
              statusCode: 400,
            ),
          ),
        ),
      );

      expect(
        find.text('This export would contain 12000 rows. Narrow the range.'),
        findsOneWidget,
      );
    });

    testWidgets('retry is offered for a lost connection, not for a 404',
        (tester) async {
      await tester.pumpWidget(
        wrapped(
          ErrorView(
            failure: const ApiException(
              message: 'The server is not reachable.',
              isNetworkError: true,
            ),
            onRetry: () {},
          ),
        ),
      );
      expect(find.text('Try again'), findsOneWidget);

      await tester.pumpWidget(
        wrapped(
          ErrorView(
            failure: const ApiException(
              message: 'No vehicle with id 9 exists.',
              statusCode: 404,
            ),
            onRetry: () {},
          ),
        ),
      );
      expect(find.text('Try again'), findsNothing);
      expect(find.text('Not found'), findsOneWidget);
    });

    testWidgets('field errors are shown when there is no form to hold them',
        (tester) async {
      await tester.pumpWidget(
        wrapped(
          const ErrorView(
            failure: ApiException(
              message: 'Validation failed',
              statusCode: 400,
              fieldErrors: {'registrationNumber': 'must not be blank'},
            ),
          ),
        ),
      );

      expect(
        find.text('registrationNumber: must not be blank'),
        findsOneWidget,
      );
    });
  });
}

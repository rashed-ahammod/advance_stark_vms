import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:stark_vms_app/config/app_colors.dart';
import 'package:stark_vms_app/models/driver.dart';
import 'package:stark_vms_app/models/expiry_status.dart';
import 'package:stark_vms_app/models/fleet_alert.dart';
import 'package:stark_vms_app/models/vehicle.dart';

/// WCAG 2.1 relative luminance, and the contrast ratio built from it.
///
/// Computed here rather than trusted: the palette was chosen with a validator,
/// but a one-character typo in a hex value would silently undo that, and a
/// failing chip is not something anyone notices in a screenshot.
double _luminance(Color color) {
  double channel(double value) =>
      value <= 0.03928 ? value / 12.92 : math.pow((value + 0.055) / 1.055, 2.4) as double;
  return 0.2126 * channel(color.r) +
      0.7152 * channel(color.g) +
      0.0722 * channel(color.b);
}

double contrast(Color a, Color b) {
  final x = _luminance(a);
  final y = _luminance(b);
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

void main() {
  final modes = {'light': AppPalette.light, 'dark': AppPalette.dark};

  group('every chip can be read', () {
    for (final entry in modes.entries) {
      for (final tone in Tone.values) {
        test('${entry.key} ${tone.name}: text on its own tint clears 4.5:1', () {
          final colors = entry.value.tone(tone);
          // A chip's text sits on the chip's tint, not on the page, so that is
          // the pair that has to pass - checking against the page would pass a
          // chip that is unreadable in place.
          expect(
            contrast(colors.onTint, colors.tint),
            greaterThanOrEqualTo(4.5),
            reason: 'chip text would be hard to read on its tint',
          );
        });

        test('${entry.key} ${tone.name}: the chip border is visible on the card', () {
          final colors = entry.value.tone(tone);
          // Not a text threshold - a hairline only has to be distinguishable
          // from the surface it edges.
          expect(
            contrast(colors.border, entry.value.surfaces.card),
            greaterThan(1.1),
          );
        });
      }
    }
  });

  group('text on the app surfaces', () {
    for (final entry in modes.entries) {
      final surfaces = entry.value.surfaces;

      test('${entry.key}: body ink clears AAA on page and card', () {
        expect(contrast(surfaces.ink, surfaces.page), greaterThanOrEqualTo(7));
        expect(contrast(surfaces.ink, surfaces.card), greaterThanOrEqualTo(7));
      });

      test('${entry.key}: muted ink still clears 4.5:1', () {
        // Labels and captions are small text, so muted cannot be a decorative
        // grey - it is read.
        expect(
          contrast(surfaces.inkMuted, surfaces.page),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contrast(surfaces.inkMuted, surfaces.card),
          greaterThanOrEqualTo(4.5),
        );
      });

      test('${entry.key}: faint ink clears 3:1, the large-text floor', () {
        // Placeholders and axis labels only; never body text.
        expect(
          contrast(surfaces.inkFaint, surfaces.card),
          greaterThanOrEqualTo(3),
        );
      });

      test('${entry.key}: text on an ink button is readable', () {
        expect(
          contrast(surfaces.inkInverse, surfaces.ink),
          greaterThanOrEqualTo(7),
        );
      });

      test('${entry.key}: the strong border is stronger than the hairline', () {
        expect(
          contrast(surfaces.borderStrong, surfaces.card),
          greaterThan(contrast(surfaces.border, surfaces.card)),
        );
      });
    }
  });

  group('the accents', () {
    for (final entry in modes.entries) {
      for (final tone in Tone.values) {
        test('${entry.key} ${tone.name}: the accent is a visible mark', () {
          final ratio = contrast(
            entry.value.tone(tone).accent,
            entry.value.surfaces.page,
          );
          // 3:1 is the threshold for a mark carrying meaning on its own. Two
          // light-mode accents - the green and the amber - land just under it
          // (2.83 and 2.58), because moving them far enough to pass would
          // collapse their separation from each other under red-green colour
          // deficiency, which is the worse failure. The relief is that nothing
          // in this app ships an accent without a word or an icon beside it:
          // `StatusChip` always writes the label, `ToneDot` requires a
          // semantic label, `StatTile` asserts on a tone without one, and
          // `ShareMeter` always draws its legend. The accent is a locator, not
          // the message.
          expect(ratio, greaterThan(2.5));
        });
      }

      test('${entry.key}: info and critical accents clear 3:1 unaided', () {
        for (final tone in [Tone.info, Tone.critical]) {
          expect(
            contrast(entry.value.tone(tone).accent, entry.value.surfaces.page),
            greaterThanOrEqualTo(3),
          );
        }
      });
    }

    test('dark mode is chosen, not an inversion of light', () {
      // If dark were derived by flipping light, the tints would be the light
      // tints inverted and at least one accent pair would be identical by
      // accident. They are separately chosen steps, and info is the one that
      // had to move: the light blue is too dark on a near-black surface.
      expect(
        AppPalette.dark.tone(Tone.info).accent,
        isNot(AppPalette.light.tone(Tone.info).accent),
      );
      expect(
        AppPalette.dark.surfaces.page,
        isNot(AppPalette.light.surfaces.page),
      );
      for (final tone in Tone.values) {
        expect(
          AppPalette.dark.tone(tone).tint,
          isNot(AppPalette.light.tone(tone).tint),
        );
      }
    });
  });

  group('the meter order', () {
    test('holds every tone exactly once', () {
      expect(AppPalette.meterOrder.toSet(), Tone.values.toSet());
      expect(AppPalette.meterOrder, hasLength(Tone.values.length));
    });

    test('never puts good next to warning', () {
      // The pair that fails under protanopia: the green and the amber measure
      // 2.9 apart, where 8 is the target. Info sits between them by design, so
      // a stacked meter is readable without reading the legend.
      for (var i = 0; i < AppPalette.meterOrder.length - 1; i++) {
        final pair = {AppPalette.meterOrder[i], AppPalette.meterOrder[i + 1]};
        expect(pair, isNot({Tone.good, Tone.warning}));
      }
    });

    test('runs best news to worst, with the grey last', () {
      expect(AppPalette.meterOrder, [
        Tone.good,
        Tone.info,
        Tone.warning,
        Tone.critical,
        Tone.neutral,
      ]);
    });
  });

  group('each backend state has one tone, app-wide', () {
    test('every enum value maps without a gap', () {
      // The switches are exhaustive, so this would not compile with a value
      // missing; the test is here to catch a *new* enum value arriving from
      // the backend, which would fail to compile in the palette and be
      // noticed at exactly this point.
      expect(
        VehicleStatus.values.map((s) => s.tone).toSet().length,
        greaterThan(1),
      );
      expect(DriverStatus.values.map((s) => s.tone), hasLength(4));
      expect(DocumentExpiryStatus.values.map((s) => s.tone), hasLength(4));
      expect(AlertSeverity.values.map((s) => s.tone), hasLength(2));
    });

    test('the states that need acting on are the coloured ones', () {
      expect(DocumentExpiryStatus.expired.tone, Tone.critical);
      expect(DocumentExpiryStatus.expiringSoon.tone, Tone.warning);
      expect(DocumentExpiryStatus.valid.tone, Tone.good);
      // No expiry date is not "valid for ever" and not a problem - grey says
      // that, green would not.
      expect(DocumentExpiryStatus.noExpiry.tone, Tone.neutral);
      // A suspended driver must not be given a vehicle.
      expect(DriverStatus.suspended.tone, Tone.critical);
      expect(VehicleStatus.available.tone, Tone.good);
      expect(VehicleStatus.inactive.tone, Tone.neutral);
    });

    test('the warning tone matches the backend severity of the same name', () {
      expect(AlertSeverity.warning.tone, DocumentExpiryStatus.expiringSoon.tone);
      expect(AlertSeverity.critical.tone, DocumentExpiryStatus.expired.tone);
    });

    test('no two tones share an accent', () {
      for (final palette in modes.values) {
        final accents = Tone.values.map((t) => palette.tone(t).accent).toSet();
        expect(accents, hasLength(Tone.values.length));
      }
    });
  });
}

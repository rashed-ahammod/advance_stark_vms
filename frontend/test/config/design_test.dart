import 'package:flutter_test/flutter_test.dart';
import 'package:stark_vms_app/config/design.dart';

void main() {
  group('the spacing scale', () {
    test('only grows', () {
      const scale = [
        Gap.xs,
        Gap.sm,
        Gap.md,
        Gap.lg,
        Gap.xl,
        Gap.xxl,
        Gap.huge,
      ];
      for (var i = 1; i < scale.length; i++) {
        expect(scale[i], greaterThan(scale[i - 1]));
      }
    });

    test('every step is a whole number of pixels', () {
      // A 4.5px gap renders differently on a 1x and a 2x screen; whole numbers
      // land on the pixel grid on both.
      for (final gap in [Gap.xs, Gap.sm, Gap.md, Gap.lg, Gap.xl, Gap.xxl]) {
        expect(gap, gap.roundToDouble());
      }
    });
  });

  group('layout', () {
    test('picks its shape from the width, not from a device', () {
      expect(Layout.forWidth(390), Layout.compact);
      expect(Layout.forWidth(719), Layout.compact);
      expect(Layout.forWidth(720), Layout.medium);
      expect(Layout.forWidth(1024), Layout.medium);
      expect(Layout.forWidth(1139), Layout.medium);
      expect(Layout.forWidth(1440), Layout.expanded);
    });

    test('a zero-width window does not fall off the bottom of the scale', () {
      // It happens: a window being dragged to nothing, a test with no size set.
      expect(Layout.forWidth(0), Layout.compact);
    });

    test('only the phone layout hides the rail', () {
      expect(Layout.compact.hasRail, isFalse);
      expect(Layout.medium.hasRail, isTrue);
      expect(Layout.expanded.hasRail, isTrue);
      // A detail pane beside a list needs the width for both.
      expect(Layout.medium.hasRoomForDetail, isFalse);
      expect(Layout.expanded.hasRoomForDetail, isTrue);
    });

    test('the page breathes more as the screen grows', () {
      expect(
        Layout.compact.pagePadding,
        lessThan(Layout.medium.pagePadding),
      );
      expect(
        Layout.medium.pagePadding,
        lessThan(Layout.expanded.pagePadding),
      );
      expect(
        Layout.compact.statColumns,
        lessThan(Layout.expanded.statColumns),
      );
    });
  });

  group('motion', () {
    test('runs fast, base, slow and nothing in between', () {
      expect(Motion.fast, lessThan(Motion.base));
      expect(Motion.base, lessThan(Motion.slow));
      // Nothing in the app animates for longer than a third of a second: past
      // that an interface feels like it is thinking rather than responding.
      expect(Motion.slow.inMilliseconds, lessThanOrEqualTo(400));
    });

    test('a staggered list finishes appearing promptly', () {
      // The worst case: the last row of the longest staggered run.
      final worst = Motion.stagger * Motion.maxStaggered + Motion.base;
      expect(worst.inMilliseconds, lessThan(600));
    });
  });

  group('measurements', () {
    test('a tap target is at least the 44px minimum', () {
      expect(Measure.tapTarget, greaterThanOrEqualTo(44));
    });

    test('reading width is narrower than a page', () {
      expect(Measure.reading, lessThan(Measure.page));
      expect(Measure.card, lessThan(Measure.reading));
    });

    test('corners grow with the shape they wrap', () {
      expect(Corner.sm.x, lessThan(Corner.md.x));
      expect(Corner.md.x, lessThan(Corner.lg.x));
      expect(Corner.lg.x, lessThan(Corner.xl.x));
    });
  });
}

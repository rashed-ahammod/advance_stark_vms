import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stark_vms_app/config/app_colors.dart';
import 'package:stark_vms_app/config/app_theme.dart';
import 'package:stark_vms_app/config/design.dart';

import '../widgets/harness.dart';

void main() {
  group('the theme is built from the palette, not from shadcn defaults', () {
    for (final brightness in Brightness.values) {
      final palette = AppPalette.forBrightness(brightness);
      final theme = AppTheme.of(brightness);

      test('${brightness.name}: the surfaces come from the palette', () {
        expect(theme.colorScheme.background, palette.surfaces.page);
        expect(theme.colorScheme.card, palette.surfaces.card);
        expect(theme.colorScheme.border, palette.surfaces.border);
        expect(theme.colorScheme.mutedForeground, palette.surfaces.inkMuted);
      });

      test('${brightness.name}: primary is ink, which is the whole look', () {
        // The decision that makes the app monochrome: a primary button is
        // black (or white in dark mode), so the only colour on a screen is
        // state. If this ever becomes a hue, every screen changes character.
        expect(theme.colorScheme.primary, palette.surfaces.ink);
        expect(theme.colorScheme.primaryForeground, palette.surfaces.inkInverse);
      });

      test('${brightness.name}: destructive is the same red as a critical '
          'state', () {
        expect(
          theme.colorScheme.destructive,
          palette.tone(Tone.critical).accent,
        );
      });

      test('${brightness.name}: the focus ring is 2px and offset clear of the '
          'control', () {
        final focused = theme.decoration.focusedBorder!;
        expect(focused.top!.width, 2);
        expect(focused.offset, 2);
        expect(focused.top!.color, palette.surfaces.ink);
      });

      test('${brightness.name}: a card wears the card radius and one shadow',
          () {
        expect(theme.cardTheme.radius, Corner.card);
        expect(theme.cardTheme.shadows, hasLength(1));
        expect(theme.cardTheme.backgroundColor, palette.surfaces.card);
      });

      test('${brightness.name}: type is tightened for dense screens', () {
        // shadcn's default body is 16px; every screen here is a list or a
        // table, where a row saved is worth more than a roomy heading.
        expect(theme.textTheme.p.fontSize, lessThan(16));
        expect(theme.textTheme.p.color, palette.surfaces.ink);
        expect(theme.textTheme.muted.color, palette.surfaces.inkMuted);
      });
    }

    test('figures are tabular, so a column of them lines up', () {
      final style = AppTheme.figure(color: const Color(0xFF000000));
      expect(style.fontFeatures, contains(const FontFeature.tabularFigures()));
    });
  });

  group('context.palette follows the live theme', () {
    for (final brightness in Brightness.values) {
      testWidgets('${brightness.name}: it is read off the theme, not the '
          'platform', (tester) async {
        // The platform here is light (the test default). A widget in a dark
        // theme must still get dark surfaces, which is why the app has no
        // `AppPalette.of(context)` reading `MediaQuery`.
        late AppPalette seen;
        await tester.pumpWidget(
          wrapped(
            Builder(
              builder: (context) {
                seen = context.palette;
                return const SizedBox.shrink();
              },
            ),
            brightness: brightness,
          ),
        );

        expect(seen.brightness, brightness);
        expect(seen.surfaces.page, AppPalette.forBrightness(brightness).surfaces.page);
      });
    }

    testWidgets('a tone resolves through the context in both modes',
        (tester) async {
      late ToneColors dark;
      await tester.pumpWidget(
        wrapped(
          Builder(
            builder: (context) {
              dark = context.toneColors(Tone.warning);
              return const SizedBox.shrink();
            },
          ),
          brightness: Brightness.dark,
        ),
      );

      expect(dark.onTint, AppPalette.dark.tone(Tone.warning).onTint);
      expect(dark.onTint, isNot(AppPalette.light.tone(Tone.warning).onTint));
    });
  });
}

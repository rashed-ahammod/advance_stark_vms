import 'package:flutter/material.dart' show Scaffold;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/app_colors.dart';
import '../config/app_theme.dart';
import '../config/design.dart';
import '../providers/theme_providers.dart';
import '../widgets/app_shell.dart' show BrandMark;

/// The page both credential screens are drawn on.
///
/// Signing in and opening an account are the only two screens outside the
/// shell, and the only two a stranger sees, so they carry the product's face:
/// on a wide window an ink panel beside the form, on a phone just the form.
/// Written once, because two copies of a page this visible would drift apart
/// at the first change to either.
class AuthPage extends StatelessWidget {
  const AuthPage({super.key, required this.form});

  final Widget form;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final surfaces = context.surfaces;

    final body = Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Gap.xl),
        child: form,
      ),
    );

    return Scaffold(
      backgroundColor: surfaces.page,
      body: layout.hasRoomForDetail
          ? Row(
              children: [
                const Expanded(child: BrandPanel()),
                Expanded(child: SafeArea(child: body)),
              ],
            )
          : SafeArea(child: body),
    );
  }
}

/// The brand mark a credential form shows when there is no panel beside it.
class AuthFormHeading extends StatelessWidget {
  const AuthFormHeading({super.key});

  @override
  Widget build(BuildContext context) {
    if (Layout.of(context).hasRoomForDetail) {
      return const SizedBox.shrink();
    }
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: BrandMark(showWords: true),
        ),
        SizedBox(height: Gap.xl),
      ],
    );
  }
}

/// The light/dark switch that sits at the foot of a credential form.
///
/// It belongs here rather than only inside the app: somebody who finds the
/// sign-in screen painful to read in the dark should not have to sign in
/// first to fix it.
class ThemeToggleLink extends ConsumerWidget {
  const ThemeToggleLink({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = ShadTheme.of(context).brightness == Brightness.dark;
    return Align(
      child: ShadButton.ghost(
        onPressed: () => ref
            .read(themeModeProvider.notifier)
            .toggle(ShadTheme.of(context).brightness),
        leading: Icon(
          dark ? LucideIcons.sun : LucideIcons.moon,
          size: Measure.iconSm,
        ),
        child: Text(dark ? 'Light theme' : 'Dark theme'),
      ),
    );
  }
}

/// The ink panel beside the form on a wide window.
///
/// Deliberately not a photograph of a truck: a stock image would be the one
/// uncontrolled colour in an app whose whole discipline is that colour means
/// state. Ink, the monogram and three plain lines do the job.
class BrandPanel extends StatelessWidget {
  const BrandPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final texts = context.texts;
    // On the ink panel, text is the inverse ink; the quieter lines are the
    // same colour at 72%, which still clears 7:1 against the panel.
    final onPanel = surfaces.inkInverse;
    final quiet = onPanel.withValues(alpha: 0.72);

    return ColoredBox(
      color: surfaces.ink,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(Gap.huge),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: onPanel,
                  borderRadius: Corner.card,
                ),
                child: SizedBox.square(
                  dimension: 46,
                  child: Center(
                    child: Text(
                      'S',
                      style: texts.h2.copyWith(
                        color: surfaces.ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: Gap.xl),
              Text(
                'Stark Group\nvehicle management',
                style: texts.h1Large.copyWith(color: onPanel, height: 1.15),
              ),
              const SizedBox(height: Gap.lg),
              Text(
                'The fleet, its drivers, their papers and every service - in '
                'one place, with the dates that matter counted down for you.',
                style: texts.lead.copyWith(color: quiet),
              ),
              const SizedBox(height: Gap.huge),
              for (final line in const [
                (LucideIcons.car, 'Every vehicle, with its driver and status'),
                (
                  LucideIcons.fileText,
                  'Papers that tell you before they lapse',
                ),
                (LucideIcons.wrench, 'Services recorded, and the next one due'),
              ]) ...[
                Row(
                  children: [
                    Icon(line.$1, size: Measure.iconMd, color: quiet),
                    const SizedBox(width: Gap.md),
                    Expanded(
                      child: Text(
                        line.$2,
                        style: texts.small.copyWith(color: quiet),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Gap.md),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A tinted line of explanation above the form.
class Notice extends StatelessWidget {
  const Notice({
    super.key,
    required this.tone,
    required this.icon,
    required this.message,
  });

  final Tone tone;
  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = context.toneColors(tone);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.tint,
        borderRadius: Corner.control,
        border: Border.all(color: colors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(Gap.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: Measure.iconMd, color: colors.onTint),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: Text(
                message,
                style: context.texts.muted.copyWith(
                  color: colors.onTint,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A turning ring, for the one place in the app that waits on a request it
/// cannot show the shape of.
///
/// Hand-rolled rather than Material's: this app's only Material import is the
/// `Scaffold`, and a progress indicator would drag in a theme whose colours
/// are not these.
class Spinner extends StatefulWidget {
  const Spinner({super.key});

  @override
  State<Spinner> createState() => _SpinnerState();
}

class _SpinnerState extends State<Spinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RotationTransition(
      turns: _controller,
      child: Icon(
        LucideIcons.loaderCircle,
        size: Measure.iconSm,
        color: context.surfaces.inkInverse,
      ),
    );
  }
}

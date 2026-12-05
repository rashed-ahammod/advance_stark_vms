import 'package:flutter/material.dart' show Scaffold;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/app_colors.dart';
import '../config/app_theme.dart';
import '../config/design.dart';
import '../providers/auth_providers.dart';
import '../providers/theme_providers.dart';
import '../widgets/app_shell.dart' show BrandMark;

/// Signing in.
///
/// The only screen in the app that is not behind the shell, and the only one a
/// stranger sees, so it carries the product's face: on a wide window an ink
/// panel beside the form, on a phone just the form. The form itself is the
/// same widget in both.
///
/// What it is careful about is the *failure* cases, because they are the ones
/// people meet: a wrong password, a server that is not running, a session that
/// expired while the app was closed, and a request that is simply slow. Each
/// gets its own words. A bare "login failed" would cover all four and help
/// with none.
class LoginScreen extends ConsumerWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final surfaces = context.surfaces;

    const form = Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(Gap.xl),
        child: LoginForm(),
      ),
    );

    return Scaffold(
      backgroundColor: surfaces.page,
      body: layout.hasRoomForDetail
          ? const Row(
              children: [
                Expanded(child: _BrandPanel()),
                Expanded(child: SafeArea(child: form)),
              ],
            )
          : const SafeArea(child: form),
    );
  }
}

/// The ink panel beside the form on a wide window.
///
/// Deliberately not a photograph of a truck: a stock image would be the one
/// uncontrolled colour in an app whose whole discipline is that colour means
/// state. Ink, the monogram and three plain lines do the job.
class _BrandPanel extends StatelessWidget {
  const _BrandPanel();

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

/// The form, and everything it has to say back.
class LoginForm extends ConsumerStatefulWidget {
  const LoginForm({super.key});

  @override
  ConsumerState<LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends ConsumerState<LoginForm> {
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _passwordFocus = FocusNode();

  bool _showPassword = false;

  /// The app's own complaints, kept apart from the server's: the provider owns
  /// the server's field errors, and overwriting them with a local check would
  /// throw away what the backend said.
  String? _usernameMissing;
  String? _passwordMissing;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final username = _username.text.trim();
    final password = _password.text;

    setState(() {
      _usernameMissing = username.isEmpty ? 'Enter your username' : null;
      _passwordMissing = password.isEmpty ? 'Enter your password' : null;
    });
    if (username.isEmpty || password.isEmpty) {
      // No request: the backend would answer 401 to a blank password and the
      // screen would then wrongly say the details do not match.
      return;
    }

    await ref
        .read(loginFormProvider.notifier)
        .submit(username: username, password: password);
  }

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final surfaces = context.surfaces;
    final layout = Layout.of(context);
    final form = ref.watch(loginFormProvider);
    final sessionExpired = ref.watch(authProvider).sessionExpired;
    final busy = form.isSubmitting;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: Measure.card),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The brand is already on the panel when there is one.
          if (!layout.hasRoomForDetail) ...[
            const Align(
              alignment: Alignment.centerLeft,
              child: BrandMark(showWords: true),
            ),
            const SizedBox(height: Gap.xl),
          ],
          Text('Sign in', style: texts.h1),
          const SizedBox(height: Gap.xs + 2),
          Text(
            'With the username and password you were given.',
            style: texts.muted.copyWith(color: surfaces.inkMuted),
          ),
          const SizedBox(height: Gap.xl),
          if (sessionExpired && form.generalError == null) ...[
            const _Notice(
              tone: Tone.info,
              icon: LucideIcons.clock,
              message:
                  'Your session ended, so you have been signed out. '
                  'Signing in again picks up where you left off.',
            ),
            const SizedBox(height: Gap.lg),
          ],
          if (form.generalError != null) ...[
            // The server's own sentence, or the network's - never a paraphrase.
            _Notice(
              tone: Tone.critical,
              icon: LucideIcons.circleAlert,
              message: form.generalError!,
            ),
            const SizedBox(height: Gap.lg),
          ],
          _Field(
            label: 'Username',
            error: _usernameMissing ?? form.fieldErrors['username'],
            child: ShadInput(
              controller: _username,
              enabled: !busy,
              autofocus: true,
              placeholder: const Text('admin'),
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.username],
              onChanged: (_) {
                if (_usernameMissing != null) {
                  setState(() => _usernameMissing = null);
                }
                ref
                    .read(loginFormProvider.notifier)
                    .clearFieldError('username');
              },
              onSubmitted: (_) => _passwordFocus.requestFocus(),
            ),
          ),
          const SizedBox(height: Gap.lg),
          _Field(
            label: 'Password',
            error: _passwordMissing ?? form.fieldErrors['password'],
            child: ShadInput(
              controller: _password,
              focusNode: _passwordFocus,
              enabled: !busy,
              obscureText: !_showPassword,
              placeholder: const Text('Your password'),
              autofillHints: const [AutofillHints.password],
              textInputAction: TextInputAction.done,
              // A password that can be shown is a password people mistype
              // less; nothing here is worth hiding from the person typing it.
              trailing: ShadButton.ghost(
                height: 24,
                width: 24,
                padding: EdgeInsets.zero,
                onPressed: () => setState(() => _showPassword = !_showPassword),
                leading: Icon(
                  _showPassword ? LucideIcons.eyeOff : LucideIcons.eye,
                  size: Measure.iconSm,
                ),
              ),
              onChanged: (_) {
                if (_passwordMissing != null) {
                  setState(() => _passwordMissing = null);
                }
                ref
                    .read(loginFormProvider.notifier)
                    .clearFieldError('password');
              },
              // Enter submits, wherever the caret is: a two-field form that
              // needs the mouse to finish is a form people fight.
              onSubmitted: (_) => _submit(),
            ),
          ),
          const SizedBox(height: Gap.xl),
          ShadButton(
            onPressed: busy ? null : _submit,
            height: Measure.tapTarget,
            leading: busy ? const _Spinner() : null,
            child: Text(busy ? 'Signing in' : 'Sign in'),
          ),
          if (form.isSlow) ...[
            const SizedBox(height: Gap.md),
            Text(
              'Still waiting on the server. The first request after it starts '
              'can take a while.',
              style: texts.muted.copyWith(color: surfaces.inkMuted),
              textAlign: TextAlign.center,
            ),
          ],
          const SizedBox(height: Gap.xl),
          Align(
            child: ShadButton.ghost(
              onPressed: () => ref
                  .read(themeModeProvider.notifier)
                  .toggle(ShadTheme.of(context).brightness),
              leading: Icon(
                ShadTheme.of(context).brightness == Brightness.dark
                    ? LucideIcons.sun
                    : LucideIcons.moon,
                size: Measure.iconSm,
              ),
              child: Text(
                ShadTheme.of(context).brightness == Brightness.dark
                    ? 'Light theme'
                    : 'Dark theme',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A labelled field with room for one message underneath.
///
/// The message takes the critical tone's ink rather than its accent: it is
/// text, and text has to clear 4.5:1.
class _Field extends StatelessWidget {
  const _Field({required this.label, required this.child, this.error});

  final String label;
  final Widget child;
  final String? error;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: context.texts.small),
        const SizedBox(height: Gap.sm - 2),
        child,
        if (error != null) ...[
          const SizedBox(height: Gap.xs + 2),
          Row(
            children: [
              Icon(
                LucideIcons.circleAlert,
                size: Measure.iconSm,
                color: context.toneColors(Tone.critical).onTint,
              ),
              const SizedBox(width: Gap.xs + 2),
              Expanded(
                child: Text(
                  error!,
                  style: context.texts.muted.copyWith(
                    color: context.toneColors(Tone.critical).onTint,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// A tinted line of explanation above the form.
class _Notice extends StatelessWidget {
  const _Notice({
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
class _Spinner extends StatefulWidget {
  const _Spinner();

  @override
  State<_Spinner> createState() => _SpinnerState();
}

class _SpinnerState extends State<_Spinner>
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

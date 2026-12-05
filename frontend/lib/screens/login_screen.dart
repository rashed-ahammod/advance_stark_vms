import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/app_colors.dart';
import '../config/app_theme.dart';
import '../config/design.dart';
import '../providers/auth_providers.dart';
import '../widgets/labelled_field.dart';
import 'auth_page.dart';
import 'register_screen.dart';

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
    return const AuthPage(form: LoginForm());
  }
}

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
    final form = ref.watch(loginFormProvider);
    final sessionExpired = ref.watch(authProvider).sessionExpired;
    final busy = form.isSubmitting;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: Measure.card),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The brand is already on the panel when there is one.
          const AuthFormHeading(),
          Text('Sign in', style: texts.h1),
          const SizedBox(height: Gap.xs + 2),
          Text(
            'With the username and password you were given.',
            style: texts.muted.copyWith(color: surfaces.inkMuted),
          ),
          const SizedBox(height: Gap.xl),
          if (sessionExpired && form.generalError == null) ...[
            const Notice(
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
            Notice(
              tone: Tone.critical,
              icon: LucideIcons.circleAlert,
              message: form.generalError!,
            ),
            const SizedBox(height: Gap.lg),
          ],
          LabelledField(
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
          LabelledField(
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
            leading: busy ? const Spinner() : null,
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
          _CreateAccountLink(busy: busy),
          const SizedBox(height: Gap.md),
          const ThemeToggleLink(),
        ],
      ),
    );
  }
}

/// The way to the sign-up screen.
///
/// A line under the form rather than a second button beside "Sign in": almost
/// everybody arriving here already has an account, and two buttons of equal
/// weight would make them stop and read before doing the usual thing.
class _CreateAccountLink extends StatelessWidget {
  const _CreateAccountLink({required this.busy});

  final bool busy;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final surfaces = context.surfaces;

    // A Wrap, not a Row: on a narrow phone the sentence and the link together
    // are wider than the screen, and a Row would clip the link rather than
    // let it fall to the next line.
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          'No account yet?',
          style: texts.muted.copyWith(color: surfaces.inkMuted),
        ),
        ShadButton.link(
          // Disabled while a sign-in is in flight, like everything else on the
          // form: leaving in the middle of a request that is about to succeed
          // would sign them in behind the screen they just opened.
          onPressed: busy
              ? null
              : () => Navigator.of(context).push(registerRoute()),
          child: const Text('Create one'),
        ),
      ],
    );
  }
}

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

/// The rules the server will apply, applied here first.
///
/// Not a second opinion: they are copied from `RegisterRequest` on the
/// backend, which checks them again and has the last word. They exist so that
/// a password one character short is answered instantly by the field itself
/// rather than by a round trip to Singapore.
const int _minPasswordLength = 8;

/// BCrypt hashes at most 72 bytes and drops the rest without saying so, which
/// is why the server refuses a longer password instead of quietly shortening
/// it. The form says so before anyone types the seventy-third character.
const int _maxPasswordLength = 72;

const int _minUsernameLength = 3;
const int _maxUsernameLength = 50;

final _usernameShape = RegExp(r'^[A-Za-z0-9._-]+$');

Route<void> registerRoute() {
  return PageRouteBuilder<void>(
    transitionDuration: Motion.base,
    reverseTransitionDuration: Motion.fast,
    pageBuilder: (context, animation, _) => const RegisterScreen(),
    transitionsBuilder: (context, animation, _, child) {
      return FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Motion.enter),
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.04, 0),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: animation, curve: Motion.enter)),
          child: child,
        ),
      );
    },
  );
}

/// Opening an account.
///
/// Drawn on the same page as signing in, down to the panel, so arriving here
/// does not feel like leaving the product. What differs is that this form can
/// be wrong in ways the reader can fix before sending it, so it says the rules
/// up front instead of letting the server deliver them one round trip later.
class RegisterScreen extends ConsumerWidget {
  const RegisterScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return const AuthPage(form: RegisterForm());
  }
}

class RegisterForm extends ConsumerStatefulWidget {
  const RegisterForm({super.key});

  @override
  ConsumerState<RegisterForm> createState() => _RegisterFormState();
}

class _RegisterFormState extends ConsumerState<RegisterForm> {
  final _fullName = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _usernameFocus = FocusNode();
  final _passwordFocus = FocusNode();

  bool _showPassword = false;

  /// The app's own complaints, kept apart from the server's: the provider owns
  /// what the backend said, and overwriting it with a local check would throw
  /// away the more authoritative answer.
  String? _fullNameProblem;
  String? _usernameProblem;
  String? _passwordProblem;

  @override
  void dispose() {
    _fullName.dispose();
    _username.dispose();
    _password.dispose();
    _usernameFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  String? _checkFullName(String value) {
    if (value.isEmpty) return 'Enter the name to show in the app';
    if (value.length > 100) return 'Use 100 characters or fewer';
    return null;
  }

  String? _checkUsername(String value) {
    if (value.isEmpty) return 'Choose a username';
    if (value.length < _minUsernameLength) {
      return 'Use at least $_minUsernameLength characters';
    }
    if (value.length > _maxUsernameLength) {
      return 'Use $_maxUsernameLength characters or fewer';
    }
    if (!_usernameShape.hasMatch(value)) {
      return 'Letters, digits, dots, underscores and hyphens only';
    }
    return null;
  }

  String? _checkPassword(String value) {
    if (value.isEmpty) return 'Enter a password';
    if (value.length < _minPasswordLength) {
      return 'Use at least $_minPasswordLength characters';
    }
    if (value.length > _maxPasswordLength) {
      return 'Use $_maxPasswordLength characters or fewer';
    }
    return null;
  }

  Future<void> _submit() async {
    final fullName = _fullName.text.trim();
    final username = _username.text.trim();
    final password = _password.text;

    setState(() {
      _fullNameProblem = _checkFullName(fullName);
      _usernameProblem = _checkUsername(username);
      _passwordProblem = _checkPassword(password);
    });

    if (_fullNameProblem != null ||
        _usernameProblem != null ||
        _passwordProblem != null) {
      // Every problem at once, and no request: the server would answer the
      // same way a second later, and sending it would only add the wait.
      return;
    }

    final created = await ref
        .read(registerFormProvider.notifier)
        .submit(username: username, password: password, fullName: fullName);

    // The gate below this screen swaps to the app the moment the session
    // lands, but this page is pushed on top of the sign-in screen and would
    // stay there over it. Popping leaves nothing of the sign-in flow behind.
    if (created && mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final surfaces = context.surfaces;
    final form = ref.watch(registerFormProvider);
    final busy = form.isSubmitting;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: Measure.card),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AuthFormHeading(),
          Text('Create an account', style: texts.h1),
          const SizedBox(height: Gap.xs + 2),
          Text(
            'Everyone here sees and changes the same fleet, so pick a name '
            'your colleagues will recognise.',
            style: texts.muted.copyWith(color: surfaces.inkMuted),
          ),
          const SizedBox(height: Gap.xl),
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
            label: 'Full name',
            error: _fullNameProblem ?? form.fieldErrors['fullName'],
            child: ShadInput(
              controller: _fullName,
              enabled: !busy,
              autofocus: true,
              placeholder: const Text('Rahim Uddin'),
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.name],
              onChanged: (_) {
                if (_fullNameProblem != null) {
                  setState(() => _fullNameProblem = null);
                }
                ref
                    .read(registerFormProvider.notifier)
                    .clearFieldError('fullName');
              },
              onSubmitted: (_) => _usernameFocus.requestFocus(),
            ),
          ),
          const SizedBox(height: Gap.lg),
          LabelledField(
            label: 'Username',
            hint: 'Letters, digits, dots, underscores and hyphens',
            error: _usernameProblem ?? form.fieldErrors['username'],
            child: ShadInput(
              controller: _username,
              focusNode: _usernameFocus,
              enabled: !busy,
              placeholder: const Text('rahim'),
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.newUsername],
              onChanged: (_) {
                if (_usernameProblem != null) {
                  setState(() => _usernameProblem = null);
                }
                ref
                    .read(registerFormProvider.notifier)
                    .clearFieldError('username');
              },
              onSubmitted: (_) => _passwordFocus.requestFocus(),
            ),
          ),
          const SizedBox(height: Gap.lg),
          LabelledField(
            label: 'Password',
            hint: 'At least $_minPasswordLength characters',
            error: _passwordProblem ?? form.fieldErrors['password'],
            child: ShadInput(
              controller: _password,
              focusNode: _passwordFocus,
              enabled: !busy,
              obscureText: !_showPassword,
              placeholder: const Text('Choose a password'),
              autofillHints: const [AutofillHints.newPassword],
              textInputAction: TextInputAction.done,
              // Shown on request, as on the sign-in screen: a password that
              // can be read is a password people mistype less, and nothing
              // here is worth hiding from the person typing it.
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
                if (_passwordProblem != null) {
                  setState(() => _passwordProblem = null);
                }
                ref
                    .read(registerFormProvider.notifier)
                    .clearFieldError('password');
              },
              onSubmitted: (_) => _submit(),
            ),
          ),
          const SizedBox(height: Gap.xl),
          ShadButton(
            onPressed: busy ? null : _submit,
            height: Measure.tapTarget,
            leading: busy ? const Spinner() : null,
            child: Text(busy ? 'Creating the account' : 'Create account'),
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
          // A Wrap, not a Row: the sentence and the link together are wider
          // than a narrow phone, and a Row would clip the link rather than
          // let it fall to the next line.
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Already have an account?',
                style: texts.muted.copyWith(color: surfaces.inkMuted),
              ),
              ShadButton.link(
                onPressed: busy ? null : () => Navigator.of(context).pop(),
                child: const Text('Sign in'),
              ),
            ],
          ),
          const SizedBox(height: Gap.md),
          const ThemeToggleLink(),
        ],
      ),
    );
  }
}

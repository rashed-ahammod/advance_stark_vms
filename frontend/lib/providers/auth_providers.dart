import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce/hive.dart';

import '../config/api_config.dart';
import '../models/auth.dart';
import '../repositories/api_exception.dart';
import '../repositories/session_store.dart';
import 'api_providers.dart';

/// The opened session box. Overridden in `main()`; see [prefsBoxProvider] for
/// why this throws rather than defaulting.
final sessionBoxProvider = Provider<Box<dynamic>>((ref) {
  throw StateError(
    'sessionBoxProvider must be overridden with an opened Hive box in main().',
  );
});

final sessionStoreProvider = Provider<SessionStore>((ref) {
  final store = SessionStore(ref.watch(sessionBoxProvider));
  ref.onDispose(store.dispose);
  return store;
});

enum AuthStatus {
  /// A stored token is being checked against `/auth/me`.
  checking,
  authenticated,
  unauthenticated,
}

class AuthState {
  const AuthState({
    required this.status,
    this.user,
    this.sessionExpired = false,
  });

  final AuthStatus status;
  final AppUser? user;

  /// True when the user was signed out by a token the server rejected rather
  /// than by pressing sign out, so the login screen can say why they are
  /// looking at it again.
  final bool sessionExpired;

  bool get isAuthenticated => status == AuthStatus.authenticated;
}

/// Owns the session: restores it at start-up, checks it, and lets it go when
/// the server stops accepting the token.
class AuthNotifier extends Notifier<AuthState> {
  /// Set while [signOut] clears the store, so the store listener does not
  /// mistake a deliberate sign-out for an expired session.
  bool _clearingForSignOut = false;

  @override
  AuthState build() {
    final store = ref.watch(sessionStoreProvider);
    store.addListener(_onSessionChanged);
    ref.onDispose(() => store.removeListener(_onSessionChanged));

    if (store.token == null) {
      // Nothing stored, or what is stored is already past its expiry.
      return const AuthState(status: AuthStatus.unauthenticated);
    }

    Future.microtask(_checkStoredSession);
    return AuthState(status: AuthStatus.checking, user: store.user);
  }

  /// Confirms a restored token is still good.
  ///
  /// The distinction that matters: a `401` means the token is finished, but a
  /// timeout means nothing about the token at all. Signing somebody out
  /// because their train went into a tunnel would be the worse bug, so a
  /// network failure keeps the restored session and lets the next real request
  /// decide.
  Future<void> _checkStoredSession() async {
    // Read before the request: by the time the answer arrives this notifier
    // may have been rebuilt or disposed, and reading through `ref` then would
    // throw rather than simply have nowhere to put the result.
    final store = ref.read(sessionStoreProvider);
    final repository = ref.read(authRepositoryProvider);

    try {
      final user = await repository.me();
      // Admit them first; refreshing the cached copy is write-behind and must
      // not hold the UI on disk.
      _report(AuthState(status: AuthStatus.authenticated, user: user));
      await store.updateUser(user);
    } on ApiException catch (failure) {
      if (failure.isUnauthorized) {
        _report(
          const AuthState(
            status: AuthStatus.unauthenticated,
            sessionExpired: true,
          ),
        );
      } else {
        _report(AuthState(status: AuthStatus.authenticated, user: store.user));
      }
    } on Object {
      _report(AuthState(status: AuthStatus.authenticated, user: store.user));
    }
  }

  /// Applies a result only while there is still a notifier to apply it to.
  ///
  /// The session check outlives its own notifier in one real case: a `401`
  /// reaches the Dio interceptor, which clears the session, which rebuilds
  /// this provider - and the check's own answer arrives afterwards, with
  /// nowhere left to go.
  void _report(AuthState next) {
    if (ref.mounted) {
      state = next;
    }
  }

  /// Reacts to the session being cleared from somewhere else - in practice the
  /// Dio error interceptor, after a `401` on any protected endpoint.
  void _onSessionChanged() {
    if (_clearingForSignOut) {
      return;
    }
    final store = ref.read(sessionStoreProvider);
    if (store.token == null && state.status != AuthStatus.unauthenticated) {
      state = const AuthState(
        status: AuthStatus.unauthenticated,
        sessionExpired: true,
      );
    }
  }

  void onSignedIn(AppUser user) {
    state = AuthState(status: AuthStatus.authenticated, user: user);
  }

  Future<void> signOut() async {
    _clearingForSignOut = true;
    try {
      await ref.read(sessionStoreProvider).clear();
    } finally {
      _clearingForSignOut = false;
    }
    state = const AuthState(status: AuthStatus.unauthenticated);
  }
}

final authProvider = NotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);

/// What a credential form needs to draw itself while a request is in flight.
///
/// Shared by signing in and signing up: both have one button that must go
/// quiet, one wait that may need explaining, one sentence from the server and
/// one message per field. Two copies of this would drift.
class AuthFormState {
  const AuthFormState({
    this.isSubmitting = false,
    this.isSlow = false,
    this.generalError,
    this.fieldErrors = const {},
  });

  final bool isSubmitting;

  /// Set once the request has been running long enough that the wait needs
  /// explaining - a cold server can take the best part of a minute, and a bare
  /// spinner for that long reads as a hang.
  final bool isSlow;

  final String? generalError;
  final Map<String, String> fieldErrors;

  AuthFormState copyWith({
    bool? isSubmitting,
    bool? isSlow,
    String? generalError,
    Map<String, String>? fieldErrors,
  }) {
    return AuthFormState(
      isSubmitting: isSubmitting ?? this.isSubmitting,
      isSlow: isSlow ?? this.isSlow,
      generalError: generalError,
      fieldErrors: fieldErrors ?? this.fieldErrors,
    );
  }
}

class LoginFormNotifier extends Notifier<AuthFormState> {
  @override
  AuthFormState build() => const AuthFormState();

  /// Clears the server's complaint about one field once the user edits it;
  /// leaving it there while they type reads as the app arguing with them.
  void clearFieldError(String field) {
    if (!state.fieldErrors.containsKey(field)) {
      return;
    }
    state = state.copyWith(
      fieldErrors: Map<String, String>.of(state.fieldErrors)..remove(field),
    );
  }

  void clearErrors() {
    state = const AuthFormState();
  }

  /// Signs in and stores the session. True when the user is now signed in.
  ///
  /// Everything it needs is read **before** the request goes out. This
  /// provider is auto-disposed, so if the user leaves the sign-in screen while
  /// the request is in flight, the notifier is gone by the time the answer
  /// arrives - but the sign-in itself succeeded, and the session must still be
  /// stored. Reading through `ref` after the await would throw instead, and
  /// lose a session the server has already granted.
  Future<bool> submit({
    required String username,
    required String password,
  }) async {
    final repository = ref.read(authRepositoryProvider);
    final store = ref.read(sessionStoreProvider);
    final auth = ref.read(authProvider.notifier);

    state = const AuthFormState(isSubmitting: true);

    final slowTimer = Timer(ApiConfig.slowRequestHint, () {
      if (ref.mounted && state.isSubmitting) {
        state = const AuthFormState(isSubmitting: true, isSlow: true);
      }
    });

    try {
      final result = await repository.login(username, password);

      await store.save(
        token: result.token,
        user: result.user,
        expiresInSeconds: result.expiresIn,
      );
      auth.onSignedIn(result.user);

      _report(const AuthFormState());
      return true;
    } on ApiException catch (failure) {
      _report(
        AuthFormState(
          generalError: failure.message,
          fieldErrors: failure.fieldErrors ?? const {},
        ),
      );
      return false;
    } on Object {
      _report(
        const AuthFormState(
          generalError: 'Something went wrong while signing in.',
        ),
      );
      return false;
    } finally {
      slowTimer.cancel();
    }
  }

  /// Shows a result only if there is still a screen to show it on.
  void _report(AuthFormState result) {
    if (ref.mounted) {
      state = result;
    }
  }
}

final loginFormProvider =
    NotifierProvider.autoDispose<LoginFormNotifier, AuthFormState>(
      LoginFormNotifier.new,
    );

/// Opening an account, and signing in with it.
///
/// A near-twin of [LoginFormNotifier] and deliberately not folded into it: the
/// two differ in the call they make and in what a failure can mean, and a
/// single notifier with a boolean for which one it is would hide that behind a
/// flag read in three places.
class RegisterFormNotifier extends Notifier<AuthFormState> {
  @override
  AuthFormState build() => const AuthFormState();

  void clearFieldError(String field) {
    if (!state.fieldErrors.containsKey(field)) {
      return;
    }
    state = state.copyWith(
      fieldErrors: Map<String, String>.of(state.fieldErrors)..remove(field),
    );
  }

  void clearErrors() {
    state = const AuthFormState();
  }

  /// Opens the account and stores the session. True when they are now signed in.
  ///
  /// Like the sign-in, everything is read before the request goes out: this
  /// provider is auto-disposed, and an account the server has already created
  /// must not be lost because the screen that asked for it went away.
  Future<bool> submit({
    required String username,
    required String password,
    required String fullName,
  }) async {
    final repository = ref.read(authRepositoryProvider);
    final store = ref.read(sessionStoreProvider);
    final auth = ref.read(authProvider.notifier);

    state = const AuthFormState(isSubmitting: true);

    final slowTimer = Timer(ApiConfig.slowRequestHint, () {
      if (ref.mounted && state.isSubmitting) {
        state = const AuthFormState(isSubmitting: true, isSlow: true);
      }
    });

    try {
      final result = await repository.register(
        username: username,
        password: password,
        fullName: fullName,
      );

      await store.save(
        token: result.token,
        user: result.user,
        expiresInSeconds: result.expiresIn,
      );
      auth.onSignedIn(result.user);

      _report(const AuthFormState());
      return true;
    } on ApiException catch (failure) {
      // When the server named the fields, the banner is left off: its sentence
      // is those same complaints strung together, and showing both says
      // everything twice while pointing at nothing.
      _report(
        AuthFormState(
          generalError: failure.hasFieldErrors ? null : failure.message,
          fieldErrors: failure.fieldErrors ?? const {},
        ),
      );
      return false;
    } on Object {
      _report(
        const AuthFormState(
          generalError: 'Something went wrong while creating the account.',
        ),
      );
      return false;
    } finally {
      slowTimer.cancel();
    }
  }

  void _report(AuthFormState result) {
    if (ref.mounted) {
      state = result;
    }
  }
}

final registerFormProvider =
    NotifierProvider.autoDispose<RegisterFormNotifier, AuthFormState>(
      RegisterFormNotifier.new,
    );

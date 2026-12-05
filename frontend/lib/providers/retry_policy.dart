import '../repositories/api_exception.dart';

/// When a failed provider is worth trying again.
///
/// Riverpod's own default retries almost anything up to ten times with
/// backoff, and a provider that is retrying reports `isLoading` **and**
/// `hasError` at the same time while its future stays pending. For this app
/// that is wrong twice over: a `400` or a `409` is a decision the server made
/// and will make again, so retrying it only delays the message the user needs;
/// and a screen awaiting such a provider would hang rather than show it.
///
/// So only a request that never got an answer is retried - no connection, or a
/// timeout - and only three times. Everything else surfaces immediately, and
/// trying again becomes something the user asks for.
///
/// Passed to every `ProviderScope` and `ProviderContainer` the app builds -
/// including the ones in tests, so a test observes the same behaviour the user
/// gets. It cannot be wrapped in a helper that returns a scope, because
/// `flutter_riverpod` does not export the `Override` type a helper would have
/// to name.
Duration? retryOnlyWhenUnanswered(int retryCount, Object error) {
  if (error is! ApiException || !error.isNetworkError) {
    return null;
  }
  if (retryCount >= 3) {
    return null;
  }
  return Duration(milliseconds: 300 * (1 << retryCount));
}

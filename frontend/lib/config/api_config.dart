/// Where the backend is and how long the client waits for it.
///
/// Nothing here is read from a file at runtime: the base URL is a compile-time
/// constant supplied with `--dart-define`, so a release build cannot be pointed
/// at the wrong server by editing an asset, and the debug default is the local
/// backend. Run against another host with:
///
/// ```
/// flutter run --dart-define=API_BASE_URL=https://vms.example.com/api
/// ```
class ApiConfig {
  const ApiConfig._();

  /// The API root, including `/api`. The backend serves on port 9001.
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:9001/api',
  );

  /// The one endpoint outside the API root: Spring's health probe, used by the
  /// "is the server even up?" check rather than guessing from a failed login.
  static String get healthUrl {
    final root = baseUrl.endsWith('/api')
        ? baseUrl.substring(0, baseUrl.length - '/api'.length)
        : baseUrl;
    return '$root/actuator/health';
  }

  /// Long enough for a sleeping server to wake up.
  ///
  /// On a local backend connecting is either instant or hopeless, and 30
  /// seconds was plenty. A free hosting tier stops the container after a
  /// quarter of an hour idle and starts it again on the next request, which
  /// takes the better part of a minute - so the first request after a quiet
  /// morning would have failed on a server that was about to answer perfectly
  /// well. Waiting is the honest thing to do there; the slow-request hint
  /// above already tells the reader something is taking a while.
  static const Duration connectTimeout = Duration(seconds: 90);

  /// Reading and writing get longer: an export or a photo upload is slow by
  /// nature, and cutting one off halfway is worse than waiting.
  static const Duration receiveTimeout = Duration(seconds: 90);
  static const Duration sendTimeout = Duration(seconds: 90);

  /// How long a request may run before the UI says it is being slow. Short
  /// enough to explain a stall, long enough that a normal request never shows it.
  static const Duration slowRequestHint = Duration(seconds: 4);

  /// Rows a list asks for at a time.
  static const int defaultPageSize = 20;

  /// The backend refuses a larger `size` (every list service caps at 100), so
  /// asking for more is a guaranteed 400 rather than a bigger page.
  static const int maxPageSize = 100;
}

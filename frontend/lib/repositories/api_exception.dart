/// What every repository throws when a call does not succeed.
///
/// One type, not one per domain: the screens all handle a failure the same way
/// - a message to show, a field map to scatter over a form, and a flag saying
/// whether the server was even reachable. Nine near-identical classes would
/// only mean nine places to forget a case.
class ApiException implements Exception {
  const ApiException({
    required this.message,
    this.statusCode,
    this.fieldErrors,
    this.isNetworkError = false,
  });

  /// Shown to the user. When the backend sent one, this is the backend's own
  /// wording - it is more specific than anything the client could invent
  /// ("Odometer cannot go backwards; it currently reads 84500").
  final String message;

  final int? statusCode;

  /// Field name to message, from a validation failure. Lets a form show the
  /// problem beside the field rather than in a banner at the top.
  final Map<String, String>? fieldErrors;

  /// True when the request never got an answer: no connection, or a timeout.
  /// The difference matters - a retry button makes sense here and not on a
  /// rejected field.
  final bool isNetworkError;

  bool get isValidationError => statusCode == 400;
  bool get isUnauthorized => statusCode == 401;
  bool get isNotFound => statusCode == 404;
  bool get isConflict => statusCode == 409;
  bool get isServerError => (statusCode ?? 0) >= 500;

  bool get hasFieldErrors => fieldErrors != null && fieldErrors!.isNotEmpty;

  /// The message for one field, if the failure named it.
  String? fieldError(String field) => fieldErrors?[field];

  @override
  String toString() => message;
}

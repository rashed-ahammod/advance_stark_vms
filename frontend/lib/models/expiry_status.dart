import 'package:json_annotation/json_annotation.dart';

/// How close a dated paper is to lapsing.
///
/// The backend derives this on every read and never stores it, so a licence
/// that lapsed overnight reads as expired the next morning without anything
/// having been written. `NO_EXPIRY` is not "valid for ever": it means no date
/// was recorded, which is a different thing to say in the UI.
@JsonEnum(fieldRename: FieldRename.screamingSnake)
enum DocumentExpiryStatus {
  noExpiry('No expiry date'),
  valid('Valid'),
  expiringSoon('Expiring soon'),
  expired('Expired');

  const DocumentExpiryStatus(this.label);
  final String label;

  /// The two the alerts feed and the dashboard count as problems.
  bool get needsAttention =>
      this == DocumentExpiryStatus.expired ||
      this == DocumentExpiryStatus.expiringSoon;
}

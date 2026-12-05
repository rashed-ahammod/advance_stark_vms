import 'package:json_annotation/json_annotation.dart';

/// How close a dated paper is to lapsing.
///
/// The backend derives this on every read and never stores it, so a licence
/// that lapsed overnight reads as expired the next morning without anything
/// having been written. `NO_EXPIRY` is not "valid for ever": it means no date
/// was recorded, which is a different thing to say in the UI.
@JsonEnum(fieldRename: FieldRename.screamingSnake)
enum DocumentExpiryStatus {
  noExpiry('NO_EXPIRY', 'No expiry date'),
  valid('VALID', 'Valid'),
  expiringSoon('EXPIRING_SOON', 'Expiring soon'),
  expired('EXPIRED', 'Expired');

  const DocumentExpiryStatus(this.wire, this.label);

  /// How the backend spells it. Needed where the value travels as a query
  /// parameter rather than inside a JSON body, which the generated encoder
  /// handles and this does not reach.
  final String wire;

  final String label;

  /// The two the alerts feed and the dashboard count as problems.
  bool get needsAttention =>
      this == DocumentExpiryStatus.expired ||
      this == DocumentExpiryStatus.expiringSoon;
}

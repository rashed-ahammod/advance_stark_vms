import 'package:json_annotation/json_annotation.dart';

part 'api_error.g.dart';

/// The body the backend sends with every failure, in one shape.
///
/// `errors` is the per-field map a validation failure carries; it is absent on
/// a conflict, a not-found or a malformed payload. The repositories lift it out
/// so a form can show the message beside the field it belongs to instead of in
/// a banner over the top.
@JsonSerializable()
class ApiError {
  const ApiError({
    this.timestamp,
    this.status,
    this.error,
    required this.message,
    this.errors,
  });

  final String? timestamp;
  final int? status;
  final String? error;
  final String message;
  final Map<String, String>? errors;

  factory ApiError.fromJson(Map<String, dynamic> json) =>
      _$ApiErrorFromJson(json);

  Map<String, dynamic> toJson() => _$ApiErrorToJson(this);
}

import 'package:json_annotation/json_annotation.dart';

part 'photo_info.g.dart';

/// What an upload answers with: the stored photo's shape, not its bytes.
///
/// The bytes are fetched separately, and that request needs the bearer token
/// like any other, so a photo cannot be shown by handing a URL to a plain
/// image widget. `photoUpdatedAt` is the cache key: the URL never changes, so
/// this stamp is the only thing that says a cached copy is stale. The backend
/// truncates it to microseconds to match the column it is stored in, so the
/// value here and the one on the vehicle or driver compare equal.
@JsonSerializable()
class PhotoInfo {
  const PhotoInfo({
    required this.id,
    required this.contentType,
    required this.sizeBytes,
    this.photoUpdatedAt,
  });

  /// The owner's id: a vehicle or driver has at most one photo, stored under
  /// its own key.
  final int id;

  final String contentType;
  final int sizeBytes;
  final DateTime? photoUpdatedAt;

  factory PhotoInfo.fromJson(Map<String, dynamic> json) =>
      _$PhotoInfoFromJson(json);

  Map<String, dynamic> toJson() => _$PhotoInfoToJson(this);
}

// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'photo_info.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

PhotoInfo _$PhotoInfoFromJson(Map<String, dynamic> json) => PhotoInfo(
  id: (json['id'] as num).toInt(),
  contentType: json['contentType'] as String,
  sizeBytes: (json['sizeBytes'] as num).toInt(),
  photoUpdatedAt: json['photoUpdatedAt'] == null
      ? null
      : DateTime.parse(json['photoUpdatedAt'] as String),
);

Map<String, dynamic> _$PhotoInfoToJson(PhotoInfo instance) => <String, dynamic>{
  'id': instance.id,
  'contentType': instance.contentType,
  'sizeBytes': instance.sizeBytes,
  'photoUpdatedAt': ?instance.photoUpdatedAt?.toIso8601String(),
};

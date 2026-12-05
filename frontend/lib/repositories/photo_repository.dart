import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../models/photo_info.dart';
import '../network/photo_api.dart';
import 'error_mapper.dart';

/// A vehicle's or a driver's one photo.
///
/// Reading one needs the bearer token, so the bytes come through here rather
/// than through an image widget given a URL. A `404` means there is no photo,
/// which is an answer rather than a failure, and is returned as null.
class PhotoRepository {
  const PhotoRepository(this._api);

  final PhotoApi _api;

  Future<PhotoInfo> saveVehiclePhoto(
    int vehicleId, {
    required Uint8List bytes,
    required String fileName,
    String? contentType,
  }) async {
    try {
      return await _api.saveVehiclePhoto(
        vehicleId,
        _part(bytes, fileName, contentType),
      );
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'photo');
    }
  }

  Future<Uint8List?> getVehiclePhoto(int vehicleId) async {
    try {
      final response = await _api.getVehiclePhoto(vehicleId);
      return Uint8List.fromList(response.data);
    } on DioException catch (error) {
      return _nullIfMissing(error);
    }
  }

  Future<void> deleteVehiclePhoto(int vehicleId) async {
    try {
      await _api.deleteVehiclePhoto(vehicleId);
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'photo');
    }
  }

  Future<PhotoInfo> saveDriverPhoto(
    int driverId, {
    required Uint8List bytes,
    required String fileName,
    String? contentType,
  }) async {
    try {
      return await _api.saveDriverPhoto(
        driverId,
        _part(bytes, fileName, contentType),
      );
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'photo');
    }
  }

  Future<Uint8List?> getDriverPhoto(int driverId) async {
    try {
      final response = await _api.getDriverPhoto(driverId);
      return Uint8List.fromList(response.data);
    } on DioException catch (error) {
      return _nullIfMissing(error);
    }
  }

  Future<void> deleteDriverPhoto(int driverId) async {
    try {
      await _api.deleteDriverPhoto(driverId);
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'photo');
    }
  }

  /// "There is no photo" is not an error to show anybody - the UI draws
  /// initials instead. Anything else is.
  Uint8List? _nullIfMissing(DioException error) {
    final mapped = mapDioError(error, subject: 'photo');
    if (mapped.isNotFound) {
      return null;
    }
    throw mapped;
  }
}

MultipartFile _part(Uint8List bytes, String fileName, String? contentType) {
  return MultipartFile.fromBytes(
    bytes,
    filename: fileName,
    contentType: contentType == null ? null : DioMediaType.parse(contentType),
  );
}

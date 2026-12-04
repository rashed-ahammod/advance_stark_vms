import 'package:dio/dio.dart';
import 'package:retrofit/retrofit.dart';

import '../models/photo_info.dart';

part 'photo_api.g.dart';

/// A vehicle's or a driver's photo: at most one each.
///
/// Fetching one needs the bearer token like any other request, so a photo URL
/// cannot be handed to a plain image widget - the bytes are read here and
/// decoded in the widget layer. The URL never changes either, which is why the
/// owner's `photoUpdatedAt` is what tells a cached copy it is stale.
@RestApi()
abstract class PhotoApi {
  factory PhotoApi(Dio dio, {String? baseUrl}) = _PhotoApi;

  /// Uploading replaces whatever was there; there is no second photo to pick
  /// between.
  @PUT('/vehicles/{vehicleId}/photo')
  @MultiPart()
  Future<PhotoInfo> saveVehiclePhoto(
    @Path('vehicleId') int vehicleId,
    @Part(name: 'file') MultipartFile file,
  );

  @GET('/vehicles/{vehicleId}/photo')
  @DioResponseType(ResponseType.bytes)
  Future<HttpResponse<List<int>>> getVehiclePhoto(
    @Path('vehicleId') int vehicleId,
  );

  @DELETE('/vehicles/{vehicleId}/photo')
  Future<void> deleteVehiclePhoto(@Path('vehicleId') int vehicleId);

  @PUT('/drivers/{driverId}/photo')
  @MultiPart()
  Future<PhotoInfo> saveDriverPhoto(
    @Path('driverId') int driverId,
    @Part(name: 'file') MultipartFile file,
  );

  @GET('/drivers/{driverId}/photo')
  @DioResponseType(ResponseType.bytes)
  Future<HttpResponse<List<int>>> getDriverPhoto(
    @Path('driverId') int driverId,
  );

  @DELETE('/drivers/{driverId}/photo')
  Future<void> deleteDriverPhoto(@Path('driverId') int driverId);
}

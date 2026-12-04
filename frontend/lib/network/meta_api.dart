import 'package:dio/dio.dart';
import 'package:retrofit/retrofit.dart';

import '../models/api_meta.dart';

part 'meta_api.g.dart';

/// What the backend accepts - enums, sortable fields, limits and the expiry
/// window - fetched once rather than copied into the client.
@RestApi()
abstract class MetaApi {
  factory MetaApi(Dio dio, {String? baseUrl}) = _MetaApi;

  @GET('/meta')
  Future<ApiMeta> getMeta();
}

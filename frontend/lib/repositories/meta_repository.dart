import 'package:dio/dio.dart';

import '../models/api_meta.dart';
import '../network/meta_api.dart';
import 'error_mapper.dart';

/// What the backend accepts. Read once per session; see [ApiMeta] for why the
/// client asks rather than keeping its own copy.
class MetaRepository {
  const MetaRepository(this._api);

  final MetaApi _api;

  Future<ApiMeta> getMeta() async {
    try {
      return await _api.getMeta();
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'server settings');
    }
  }
}

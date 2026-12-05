import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/api_meta.dart';
import 'api_providers.dart';

/// What the backend accepts, fetched once and held for the session.
///
/// Riverpod caches the result, so every sort menu, every enum dropdown and
/// every size limit in the app comes from one request. It is not stored on
/// disk on purpose: a cached copy from a previous release could offer a sort
/// field the server has since dropped, which is a `400` the user cannot
/// explain, and the request is small enough that there is nothing to save.
final apiMetaProvider = FutureProvider<ApiMeta>((ref) {
  return ref.watch(metaRepositoryProvider).getMeta();
});

/// The size and expiry limits, for the screens that only need those. Null
/// until the metadata has arrived; a caller showing a limit should wait rather
/// than invent one.
final apiLimitsProvider = Provider<MetaLimits?>((ref) {
  return ref.watch(apiMetaProvider).value?.limits;
});

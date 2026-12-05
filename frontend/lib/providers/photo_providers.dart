import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_providers.dart';

/// Which photo to read, and which version of it.
///
/// The stamp is part of the key on purpose. The photo endpoints' URLs carry no
/// version, so a replaced photo would otherwise be served from the cache this
/// provider is; `photoUpdatedAt` is what a vehicle's or a driver's response
/// sends to tell a client its copy is stale, and keying on it means a new
/// photo is a new request and an unchanged one is not.
@immutable
class PhotoRef {
  const PhotoRef(this.id, this.updatedAt);

  /// The vehicle's or the driver's id, depending on which provider is asked.
  final int id;

  final DateTime? updatedAt;

  @override
  bool operator ==(Object other) =>
      other is PhotoRef && other.id == id && other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(id, updatedAt);
}

/// A vehicle's photo bytes, or null when it has none.
///
/// Through the repository rather than an image widget given a URL, because
/// reading one needs the bearer token. A `404` is an answer - there is no
/// photo - not a failure, and comes back as null.
final vehiclePhotoProvider = FutureProvider.autoDispose
    .family<Uint8List?, PhotoRef>((ref, photo) {
      return ref.watch(photoRepositoryProvider).getVehiclePhoto(photo.id);
    });

/// A driver's photo, on the same terms.
final driverPhotoProvider = FutureProvider.autoDispose
    .family<Uint8List?, PhotoRef>((ref, photo) {
      return ref.watch(photoRepositoryProvider).getDriverPhoto(photo.id);
    });

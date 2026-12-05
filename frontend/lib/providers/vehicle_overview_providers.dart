import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/vehicle_overview.dart';
import 'api_providers.dart';

/// One vehicle's whole screen, in one request.
///
/// Not six: the vehicle, its driver, its papers, its services, its spells and
/// its alerts would otherwise arrive one at a time, each counted against a
/// slightly different moment, and the screen would assemble a day that never
/// existed. The backend composes this from the same services the dedicated
/// endpoints use and sends the day it counted against, which is what the
/// page's "as of" line shows.
///
/// Kept while the page is open and dropped when it closes: an overview is a
/// snapshot, and a stale one is worse than a fresh request.
final vehicleOverviewProvider = FutureProvider.autoDispose
    .family<VehicleOverview, int>((ref, id) {
      return ref.watch(vehicleRepositoryProvider).getOverview(id);
    });

/// Which vehicle the detail pane is showing, on a window wide enough to show
/// one beside the list. Null when none is open.
class SelectedVehicleNotifier extends Notifier<int?> {
  @override
  int? build() => null;

  void open(int id) {
    if (state != id) {
      state = id;
    }
  }

  void close() {
    if (state != null) {
      state = null;
    }
  }
}

final selectedVehicleProvider =
    NotifierProvider<SelectedVehicleNotifier, int?>(
      SelectedVehicleNotifier.new,
    );

/// Which photo to read, and which version of it.
///
/// The stamp is part of the key on purpose. The photo endpoint's URL carries
/// no version, so a replaced photo would otherwise be served from the cache
/// this provider is; `photoUpdatedAt` is what the vehicle response sends to
/// tell a client its copy is stale, and keying on it means a new photo is a
/// new request and an unchanged one is not.
@immutable
class PhotoRef {
  const PhotoRef(this.vehicleId, this.updatedAt);

  final int vehicleId;
  final DateTime? updatedAt;

  @override
  bool operator ==(Object other) =>
      other is PhotoRef &&
      other.vehicleId == vehicleId &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(vehicleId, updatedAt);
}

/// The photo's bytes, or null when the vehicle has none.
///
/// Through the repository rather than an image widget given a URL, because
/// reading one needs the bearer token. A `404` is an answer - there is no
/// photo - not a failure, and comes back as null.
final vehiclePhotoProvider = FutureProvider.autoDispose
    .family<Uint8List?, PhotoRef>((ref, photo) {
      return ref.watch(photoRepositoryProvider).getVehiclePhoto(photo.vehicleId);
    });

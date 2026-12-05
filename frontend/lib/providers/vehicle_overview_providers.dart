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

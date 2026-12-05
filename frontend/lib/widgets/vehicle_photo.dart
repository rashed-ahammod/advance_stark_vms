import 'package:flutter/foundation.dart' show Uint8List;
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/app_theme.dart';
import '../config/design.dart';
import '../models/vehicle.dart';
import 'vehicle_row.dart' show VehicleTypeIcon;

/// A vehicle's one photo, or the space where one would be.
///
/// Three states, all of them an answer rather than a failure: the bytes, "no
/// photo has been uploaded", and "the photo could not be read". The last is
/// the only one that is a problem, and it says so instead of leaving an empty
/// frame that looks like the second.
///
/// The bytes come from the repository because reading one needs the bearer
/// token; this widget is given them and never fetches, so a rebuild cannot
/// start a request.
class VehiclePhoto extends StatelessWidget {
  const VehiclePhoto({
    required this.type,
    required this.bytes,
    super.key,
    this.loading = false,
    this.failed = false,
    this.height = 220,
  });

  final VehicleType type;

  /// The photo, or null when there is none.
  final Uint8List? bytes;

  final bool loading;
  final bool failed;
  final double height;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;

    return SizedBox(
      height: height,
      width: double.infinity,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: surfaces.sunken,
          borderRadius: Corner.card,
          border: Border.all(color: surfaces.border),
        ),
        child: ClipRRect(
          borderRadius: Corner.card,
          child: switch (this) {
            VehiclePhoto(bytes: final data?) => Image.memory(
              data,
              fit: BoxFit.cover,
              width: double.infinity,
              height: height,
              // Decoded at the size it is drawn: a 2 MB photo in a 220-point
              // frame would otherwise hold the full bitmap in memory.
              cacheHeight: (height * 2).round(),
              errorBuilder: (context, _, _) => const _Placeholder(
                icon: LucideIcons.imageOff,
                message: 'This photo could not be shown',
              ),
            ),
            VehiclePhoto(failed: true) => const _Placeholder(
              icon: LucideIcons.imageOff,
              message: 'The photo could not be read',
            ),
            VehiclePhoto(loading: true) => const _Placeholder(
              icon: LucideIcons.image,
              message: 'Loading the photo',
            ),
            _ => _Placeholder(
              icon: type.icon,
              message: 'No photo',
            ),
          },
        ),
      ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 28, color: surfaces.inkFaint),
          const SizedBox(height: Gap.sm),
          Text(
            message,
            style: context.texts.muted.copyWith(color: surfaces.inkFaint),
          ),
        ],
      ),
    );
  }
}

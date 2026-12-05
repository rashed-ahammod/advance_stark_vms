import 'package:flutter/widgets.dart';

import '../config/app_theme.dart';
import '../config/design.dart';

/// A driver's or a vehicle's photo, with initials behind it.
///
/// Deliberately grey. The obvious thing to do with an avatar is to colour it
/// from a hash of the name, and this app does not: colour here means state, and
/// a fleet list of forty randomly coloured circles would drown the three amber
/// chips that actually matter. Shape and the initials do the identifying.
///
/// The image fades in over [Motion.base] rather than appearing: photos arrive
/// one request behind the row, and a hard swap makes a settled list flicker.
class AppAvatar extends StatelessWidget {
  const AppAvatar({
    required this.name,
    super.key,
    this.image,
    this.size = 36,
    this.square = false,
  });

  /// Where the initials come from. Empty is handled: a dash, not a crash.
  final String name;

  /// The loaded photo, or null while it loads or when there is none. The widget
  /// does not fetch anything itself - the photo repository owns that, and a
  /// widget that fetched would do it again on every rebuild.
  final ImageProvider? image;

  final double size;

  /// A vehicle photo is a rounded square; a person is a circle. Same widget,
  /// because the loading and fallback behaviour is identical.
  final bool square;

  /// At most two letters, from the first and last word - "Rahim Uddin" gives
  /// RU, "Rahim" gives R.
  static String initialsOf(String name) {
    final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    if (words.isEmpty) {
      return '-';
    }
    if (words.length == 1) {
      return words.first.characters.first.toUpperCase();
    }
    return (words.first.characters.first + words.last.characters.first)
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final radius = square ? Corner.control : Corner.pill;

    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: surfaces.sunken,
          borderRadius: radius,
          border: Border.all(color: surfaces.border),
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Center(
                child: Text(
                  initialsOf(name),
                  style: context.texts.small.copyWith(
                    color: surfaces.inkMuted,
                    fontWeight: FontWeight.w600,
                    fontSize: size * 0.34,
                  ),
                ),
              ),
              if (image != null)
                Image(
                  image: image!,
                  fit: BoxFit.cover,
                  // The initials stay underneath, so a photo that fails to
                  // decode leaves a named avatar rather than a grey hole.
                  frameBuilder: (context, child, frame, wasSync) =>
                      AnimatedOpacity(
                        opacity: wasSync || frame != null ? 1 : 0,
                        duration: Motion.base,
                        curve: Motion.enter,
                        child: child,
                      ),
                  errorBuilder: (context, error, stack) =>
                      const SizedBox.shrink(),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

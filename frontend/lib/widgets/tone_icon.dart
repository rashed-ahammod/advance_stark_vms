import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/app_colors.dart';

/// The icon that travels with a tone.
///
/// A coloured dot alone is not a state: roughly one man in twelve cannot tell
/// this app's green from its amber, and a greyscale print or a forced-colours
/// display flattens all five tones to the same grey. So every tone has a shape
/// as well as a colour, and the chips, badges and legends in this kit all draw
/// it. The shapes are chosen to differ in outline, not only in the glyph
/// inside: a tick, an 'i', a triangle, a cross, a dash.
extension ToneIcon on Tone {
  IconData get icon => switch (this) {
    Tone.good => LucideIcons.circleCheck,
    Tone.info => LucideIcons.info,
    Tone.warning => LucideIcons.triangleAlert,
    Tone.critical => LucideIcons.circleX,
    Tone.neutral => LucideIcons.circleMinus,
  };
}

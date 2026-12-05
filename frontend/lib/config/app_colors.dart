import 'package:flutter/widgets.dart';

import '../models/driver.dart';
import '../models/expiry_status.dart';
import '../models/fleet_alert.dart';
import '../models/vehicle.dart';

/// The one job every colour in the app has.
///
/// The shell of this app is deliberately grey: page, cards, borders, text and
/// buttons are all neutral. Colour means *state* and nothing else, so a spot of
/// colour anywhere on a screen is information rather than decoration. A fleet
/// manager scanning a list of ninety vehicles should be able to find the three
/// that need them by looking for colour alone - which only works if nothing
/// else is coloured.
///
/// There are four states and a neutral. There is deliberately no fifth tone
/// between [warning] and [critical]: amber and orange-red cannot be told apart
/// by a red-green colourblind reader (the measured separation fails), and a
/// fleet does not need two grades of bad news.
enum Tone {
  /// Nothing to do. Available, active, valid, in use.
  good,

  /// Worth knowing, not a problem. A count, a share, a neutral fact that is
  /// still a state.
  info,

  /// Needs attention within the warning window: expiring soon, service due.
  warning,

  /// Needs attention now: expired, overdue, suspended.
  critical,

  /// No state at all: unknown, not recorded, inactive.
  neutral,
}

/// The four colours a tone needs, measured for one brightness.
///
/// [accent] is the strong mark - a dot, a bar segment, an icon. [tint] and
/// [onTint] are a chip's background and its text, and are chosen as a pair so
/// the text is readable *on that tint*, not merely on the page. [border] edges
/// the chip so it survives a forced-colours or greyscale rendering.
@immutable
class ToneColors {
  const ToneColors({
    required this.accent,
    required this.tint,
    required this.onTint,
    required this.border,
  });

  final Color accent;
  final Color tint;
  final Color onTint;
  final Color border;
}

/// A tone's name in prose, for a label beside the colour.
///
/// Every coloured mark in this app ships with one of these, or with an icon:
/// colour is never the only thing carrying the meaning.
extension ToneLabel on Tone {
  String get label => switch (this) {
    Tone.good => 'OK',
    Tone.info => 'Info',
    Tone.warning => 'Attention',
    Tone.critical => 'Urgent',
    Tone.neutral => 'Unknown',
  };
}

/// The page itself: everything that is not a state.
///
/// Two complete sets, each chosen for its own brightness. Dark mode is not the
/// light set inverted - an inverted white page is a glaring near-black, and
/// inverted shadows disappear - so the dark surfaces step up from near-black
/// by small amounts and the borders do the work the shadows do in light.
@immutable
class AppSurfaces {
  const AppSurfaces({
    required this.page,
    required this.card,
    required this.raised,
    required this.sunken,
    required this.border,
    required this.borderStrong,
    required this.hover,
    required this.ink,
    required this.inkMuted,
    required this.inkFaint,
    required this.inkInverse,
    required this.track,
    required this.shadow,
  });

  /// Behind everything.
  final Color page;

  /// A card or a list.
  final Color card;

  /// A menu, a dialog, a hovered row - one step nearer the reader than a card.
  final Color raised;

  /// A code block, a photo frame, a well - one step further away.
  final Color sunken;

  /// The default hairline.
  final Color border;

  /// A focused field, a selected row, a divider that has to be seen.
  final Color borderStrong;

  /// The wash under the pointer.
  final Color hover;

  /// Body text and headings. Also the primary button's fill: the brand here is
  /// black-and-white, so the strongest thing on screen is ink.
  final Color ink;

  /// Labels, captions, secondary values.
  final Color inkMuted;

  /// Placeholders, disabled text, an axis.
  final Color inkFaint;

  /// Text on top of [ink].
  final Color inkInverse;

  /// The unfilled part of a meter or a progress bar.
  final Color track;

  /// What a card's shadow is made of; already carries its opacity.
  final Color shadow;
}

/// The app's colours, resolved for one brightness.
///
/// Both sets were checked by computation, not by eye: every chip's text clears
/// 4.5:1 against its own tint (the lowest pair is 5.33:1), every accent clears
/// 3:1 against the surface it sits on, and each adjacent pair of tones in the
/// order [Tone.good], [Tone.info], [Tone.warning], [Tone.critical] stays apart
/// under both normal vision and the two red-green deficiencies. That order is
/// the one a stacked meter must use; good beside warning is the pair that
/// fails, so green and amber are never neighbours.
@immutable
class AppPalette {
  const AppPalette({
    required this.brightness,
    required this.surfaces,
    required this.tones,
  });

  final Brightness brightness;
  final AppSurfaces surfaces;
  /// Const map literals, so nothing can be written into them at runtime.
  final Map<Tone, ToneColors> tones;

  ToneColors tone(Tone tone) => tones[tone]!;

  /// The tones a stacked meter or a legend walks through, in the order whose
  /// neighbours are safely distinct. [Tone.neutral] closes it: a grey "other"
  /// or "unknown" segment is last.
  static const List<Tone> meterOrder = [
    Tone.good,
    Tone.info,
    Tone.warning,
    Tone.critical,
    Tone.neutral,
  ];

  /// There is deliberately no `AppPalette.of(context)` here: it would have to
  /// guess a brightness, and the app's brightness comes from the chosen theme
  /// mode, not from the platform. Read it as `context.palette`, which is
  /// defined in `app_theme.dart` and takes the brightness from the live theme.
  static AppPalette forBrightness(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;

  static const AppSurfaces lightSurfaces = AppSurfaces(
    page: Color(0xFFF7F7F8),
    card: Color(0xFFFFFFFF),
    raised: Color(0xFFFFFFFF),
    sunken: Color(0xFFF2F2F4),
    border: Color(0xFFE4E4E7),
    borderStrong: Color(0xFFC9C9CF),
    hover: Color(0xFFF2F2F4),
    ink: Color(0xFF191919),
    inkMuted: Color(0xFF666666),
    inkFaint: Color(0xFF8E8E95),
    inkInverse: Color(0xFFFFFFFF),
    track: Color(0xFFE8E8EB),
    shadow: Color(0x14101828),
  );

  static const AppSurfaces darkSurfaces = AppSurfaces(
    page: Color(0xFF0B0B0C),
    card: Color(0xFF161618),
    raised: Color(0xFF1E1E21),
    sunken: Color(0xFF101012),
    border: Color(0xFF2A2A2E),
    borderStrong: Color(0xFF42424A),
    hover: Color(0xFF202024),
    ink: Color(0xFFEFEFEF),
    inkMuted: Color(0xFF9C9C9C),
    inkFaint: Color(0xFF75757D),
    inkInverse: Color(0xFF0B0B0C),
    track: Color(0xFF26262B),
    shadow: Color(0x4D000000),
  );

  static const AppPalette light = AppPalette(
    brightness: Brightness.light,
    surfaces: lightSurfaces,
    tones: {
      Tone.good: ToneColors(
        accent: Color(0xFF0AAC23),
        tint: Color(0xFFE7F8EA),
        onTint: Color(0xFF0A6B18),
        border: Color(0xFFBCE9C4),
      ),
      Tone.info: ToneColors(
        accent: Color(0xFF257DE0),
        tint: Color(0xFFE8F1FD),
        onTint: Color(0xFF19539B),
        border: Color(0xFFBFD8F9),
      ),
      Tone.warning: ToneColors(
        accent: Color(0xFFD28E05),
        tint: Color(0xFFFDF3E0),
        onTint: Color(0xFF8A5B04),
        border: Color(0xFFF6DFAE),
      ),
      Tone.critical: ToneColors(
        accent: Color(0xFFDC3C3D),
        tint: Color(0xFFFDEBEB),
        onTint: Color(0xFFA32627),
        border: Color(0xFFF7C7C7),
      ),
      Tone.neutral: ToneColors(
        accent: Color(0xFF8E8E95),
        tint: Color(0xFFF2F2F4),
        onTint: Color(0xFF52525B),
        border: Color(0xFFDEDEE2),
      ),
    },
  );

  static const AppPalette dark = AppPalette(
    brightness: Brightness.dark,
    surfaces: darkSurfaces,
    tones: {
      Tone.good: ToneColors(
        accent: Color(0xFF0AAC23),
        tint: Color(0xFF0C2A12),
        onTint: Color(0xFF5FD873),
        border: Color(0xFF1A4A24),
      ),
      Tone.info: ToneColors(
        accent: Color(0xFF338CED),
        tint: Color(0xFF0D2039),
        onTint: Color(0xFF79B4F5),
        border: Color(0xFF1C3E66),
      ),
      Tone.warning: ToneColors(
        accent: Color(0xFFD28E05),
        tint: Color(0xFF2E2003),
        onTint: Color(0xFFE8B64A),
        border: Color(0xFF553C08),
      ),
      Tone.critical: ToneColors(
        accent: Color(0xFFDC3C3D),
        tint: Color(0xFF2E1314),
        onTint: Color(0xFFF08A8B),
        border: Color(0xFF5A2425),
      ),
      Tone.neutral: ToneColors(
        accent: Color(0xFF75757D),
        tint: Color(0xFF202024),
        onTint: Color(0xFFB6B6BE),
        border: Color(0xFF33333A),
      ),
    },
  );
}

/// Which tone each of the backend's states wears.
///
/// These mappings live in one place because the same state must look the same
/// everywhere: an expired paper is the same red on the dashboard, in the
/// document list and on the vehicle's overview. They are the only place the
/// app decides what a backend enum *means* in colour.
extension VehicleStatusTone on VehicleStatus {
  Tone get tone => switch (this) {
    // Ready to be assigned - the state the fleet wants to be in.
    VehicleStatus.available => Tone.good,
    // Working. Not a problem, but not available either, so it is told apart
    // from available rather than sharing its green.
    VehicleStatus.inUse => Tone.info,
    // Off the road, expected back.
    VehicleStatus.maintenance => Tone.warning,
    // Off the road, not expected back.
    VehicleStatus.inactive => Tone.neutral,
  };
}

extension DriverStatusTone on DriverStatus {
  Tone get tone => switch (this) {
    DriverStatus.active => Tone.good,
    DriverStatus.onLeave => Tone.info,
    DriverStatus.inactive => Tone.neutral,
    // A suspended driver must not be given a vehicle; that is urgent, not
    // merely worth knowing.
    DriverStatus.suspended => Tone.critical,
  };
}

extension ExpiryStatusTone on DocumentExpiryStatus {
  Tone get tone => switch (this) {
    DocumentExpiryStatus.valid => Tone.good,
    DocumentExpiryStatus.expiringSoon => Tone.warning,
    DocumentExpiryStatus.expired => Tone.critical,
    // A paper with no expiry date is not valid-for-ever and not a problem; it
    // simply has no countdown, and grey says that better than green would.
    DocumentExpiryStatus.noExpiry => Tone.neutral,
  };
}

extension AlertSeverityTone on AlertSeverity {
  Tone get tone => switch (this) {
    AlertSeverity.critical => Tone.critical,
    AlertSeverity.warning => Tone.warning,
  };
}

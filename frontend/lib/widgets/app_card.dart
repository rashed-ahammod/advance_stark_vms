import 'package:flutter/widgets.dart';

import '../config/app_theme.dart';
import '../config/design.dart';

/// The sheet everything in this app sits on.
///
/// Why not `ShadCard`: a card here is very often a *target* - a vehicle, a
/// driver, an alert that opens something - and a target has to answer the
/// pointer. This one lifts its border and washes its surface on hover, and
/// settles by a hair when pressed, in [Motion.fast] so it reads as a response
/// rather than an animation. A card with no [onTap] has none of that and costs
/// nothing extra.
class AppCard extends StatefulWidget {
  const AppCard({
    required this.child,
    super.key,
    this.onTap,
    this.padding = const EdgeInsets.all(Gap.lg),
    this.selected = false,
    this.tint,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  /// A selected card keeps the strong border without the pointer being there,
  /// so a list shows which row the detail pane is showing.
  final bool selected;

  /// Replaces the card surface, for the rare card that is itself a state - an
  /// overdue-service panel, say, tinted with that tone.
  final Color? tint;

  final String? semanticLabel;

  @override
  State<AppCard> createState() => _AppCardState();
}

class _AppCardState extends State<AppCard> {
  bool _hovered = false;
  bool _pressed = false;

  bool get _interactive => widget.onTap != null;

  void _setHovered(bool value) {
    if (_hovered != value) {
      setState(() => _hovered = value);
    }
  }

  void _setPressed(bool value) {
    if (_pressed != value) {
      setState(() => _pressed = value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final lifted = _interactive && _hovered;

    final card = AnimatedContainer(
      duration: Motion.fast,
      curve: Motion.enter,
      padding: widget.padding,
      decoration: BoxDecoration(
        color: widget.tint ?? (lifted ? surfaces.raised : surfaces.card),
        borderRadius: Corner.card,
        border: Border.all(
          color: widget.selected || lifted
              ? surfaces.borderStrong
              : surfaces.border,
        ),
        boxShadow: [
          BoxShadow(
            color: surfaces.shadow,
            blurRadius: lifted ? 24 : 16,
            offset: Offset(0, lifted ? 4 : 2),
          ),
        ],
      ),
      child: widget.child,
    );

    if (!_interactive) {
      return Semantics(
        label: widget.semanticLabel,
        container: widget.semanticLabel != null,
        child: card,
      );
    }

    return Semantics(
      label: widget.semanticLabel,
      button: true,
      container: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => _setHovered(true),
        onExit: (_) {
          _setHovered(false);
          _setPressed(false);
        },
        child: GestureDetector(
          onTap: widget.onTap,
          onTapDown: (_) => _setPressed(true),
          onTapUp: (_) => _setPressed(false),
          onTapCancel: () => _setPressed(false),
          child: AnimatedScale(
            // Barely perceptible on purpose. A card that visibly shrinks reads
            // as a toy; one that moves half a percent reads as solid.
            scale: _pressed ? 0.995 : 1,
            duration: Motion.fast,
            curve: Motion.enter,
            child: card,
          ),
        ),
      ),
    );
  }
}

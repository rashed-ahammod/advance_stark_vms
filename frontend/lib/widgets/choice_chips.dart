import 'package:flutter/widgets.dart';

import '../config/app_theme.dart';
import '../config/design.dart';

/// One choice out of a handful, shown all at once.
///
/// For the filters that have three or four options and matter enough to stay
/// visible - a severity, a status, a date window. A dropdown would hide both
/// the options and the current answer behind a tap, and on a list screen the
/// current filter is the thing a reader most needs to be reminded of.
///
/// Selected is ink-filled, the same mark the navigation uses: in this app a
/// filled shape means "this is where you are", and colour is kept for state.
class ChoiceChips<T> extends StatelessWidget {
  const ChoiceChips({
    required this.options,
    required this.selected,
    required this.onSelect,
    super.key,
  });

  /// In the order they should be read, each with the word that names it.
  final List<(T, String)> options;

  final T selected;
  final ValueChanged<T> onSelect;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: Gap.sm,
      runSpacing: Gap.sm,
      children: [
        for (final (value, label) in options)
          _Chip(
            label: label,
            selected: value == selected,
            onTap: () => onSelect(value),
          ),
      ],
    );
  }
}

class _Chip extends StatefulWidget {
  const _Chip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_Chip> createState() => _ChipState();
}

class _ChipState extends State<_Chip> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final selected = widget.selected;

    return Semantics(
      button: true,
      selected: selected,
      label: widget.label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          behavior: HitTestBehavior.opaque,
          child: AnimatedContainer(
            duration: Motion.fast,
            curve: Motion.enter,
            padding: const EdgeInsets.symmetric(
              horizontal: Gap.md,
              vertical: Gap.sm - 1,
            ),
            decoration: BoxDecoration(
              color: selected
                  ? surfaces.ink
                  : (_hovered ? surfaces.hover : surfaces.card),
              borderRadius: Corner.pill,
              border: Border.all(
                color: selected ? surfaces.ink : surfaces.border,
              ),
            ),
            child: Text(
              widget.label,
              style: context.texts.muted.copyWith(
                color: selected ? surfaces.inkInverse : surfaces.inkMuted,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

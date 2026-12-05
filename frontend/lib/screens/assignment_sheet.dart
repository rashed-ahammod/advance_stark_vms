import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/app_colors.dart';
import '../config/app_theme.dart';
import '../config/design.dart';
import '../config/formats.dart';
import '../models/driver_assignment.dart';
import '../providers/assignment_providers.dart';
import '../repositories/api_exception.dart';
import '../widgets/app_card.dart';
import '../widgets/fact_grid.dart';
import '../widgets/notify.dart';
import '../widgets/section_header.dart';
import '../widgets/status_chip.dart';
import 'drivers_screen.dart' show driverRoute;
import 'vehicles_screen.dart' show vehicleRoute;

/// One spell, read out, with the two ways out of it.
///
/// There is nothing here that edits the spell, because the backend has no
/// endpoint that does: the history is written by handing a vehicle over and
/// taking it back, and a row is the record of that. What this sheet offers
/// instead is the act that *ends* an open spell, and the way through to the
/// vehicle and the driver it was about.
Future<void> showAssignment(
  BuildContext context, {
  required DriverAssignment spell,
  VoidCallback? onChanged,
}) {
  return showShadSheet<void>(
    context: context,
    side: Layout.of(context).isCompact
        ? ShadSheetSide.bottom
        : ShadSheetSide.right,
    builder: (sheetContext) =>
        _Assignment(spell: spell, onChanged: onChanged),
  );
}

class _Assignment extends ConsumerStatefulWidget {
  const _Assignment({required this.spell, this.onChanged});

  final DriverAssignment spell;
  final VoidCallback? onChanged;

  @override
  ConsumerState<_Assignment> createState() => _AssignmentState();
}

class _AssignmentState extends ConsumerState<_Assignment> {
  bool _busy = false;

  DriverAssignment get _spell => widget.spell;

  Future<void> _confirmRelease() async {
    final confirmed = await showShadDialog<bool>(
      context: context,
      builder: (dialogContext) => ShadDialog.alert(
        title: Text('Take ${_spell.vehicleNumber} back?'),
        description: Text(
          'This closes the spell as of now and leaves ${_spell.driverName} '
          'without a vehicle. The spell stays in the history with the days '
          'it ran; the vehicle comes off the road until somebody else takes '
          'it.',
        ),
        actions: [
          ShadButton.outline(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Leave it with them'),
          ),
          ShadButton.destructive(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Take it back'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) {
      return;
    }

    setState(() => _busy = true);
    try {
      await ref
          .read(assignmentListProvider.notifier)
          .release(_spell.vehicleId);
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop();
      widget.onChanged?.call();
      showDone(
        context,
        '${_spell.vehicleNumber} was taken back from ${_spell.driverName}',
      );
    } on ApiException catch (failure) {
      if (!mounted) {
        return;
      }
      setState(() => _busy = false);
      showFailure(
        context,
        failure,
        whileDoing: 'take ${_spell.vehicleNumber} back',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = Layout.of(context).isCompact;
    final texts = context.texts;
    final driverId = _spell.driverId;

    return ShadSheet(
      title: Text(_spell.driverName),
      description: Text(_spell.vehicleNumber),
      constraints: compact ? null : const BoxConstraints(maxWidth: 480),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: _spell.active
                ? const StatusChip(
                    label: 'Driving now',
                    tone: Tone.good,
                    icon: LucideIcons.play,
                  )
                : const StatusChip(
                    label: 'Handed back',
                    tone: Tone.neutral,
                    icon: LucideIcons.check,
                  ),
          ),
          const SizedBox(height: Gap.lg),
          FactGrid(
            facts: [
              Fact('Taken', Fmt.longDay(_spell.assignedAt)),
              // Not "today", and not a dash trailing into nothing: an open
              // spell has no release date because it has not been released.
              Fact(
                'Handed back',
                _spell.releasedAt == null
                    ? null
                    : Fmt.longDay(_spell.releasedAt),
              ),
              Fact(
                _spell.active ? 'Held so far' : 'Held for',
                '${Fmt.count(_spell.days)} '
                    '${_spell.days == 1 ? 'day' : 'days'}',
              ),
            ],
          ),
          if (driverId == null) ...[
            const SizedBox(height: Gap.lg),
            Text(
              // The spell outlives the driver record on purpose: deleting a
              // driver would otherwise erase which vehicles they had held.
              'The driver record has since been deleted. The name is the one '
              'recorded when the vehicle was handed over.',
              style: texts.muted,
            ),
          ],
          const SizedBox(height: Gap.xl),
          const SectionHeader(
            title: 'Go to',
            subtitle: 'The spell itself cannot be edited: it is a record of '
                'what happened.',
          ),
          const SizedBox(height: Gap.md),
          _Action(
            icon: LucideIcons.car,
            label: _spell.vehicleNumber,
            detail: 'The vehicle, its papers and its services',
            enabled: !_busy,
            onPressed: () {
              Navigator.of(context).pop();
              Navigator.of(context).push(vehicleRoute(_spell.vehicleId));
            },
          ),
          if (driverId != null) ...[
            const SizedBox(height: Gap.sm),
            _Action(
              icon: LucideIcons.user,
              label: _spell.driverName,
              detail: 'The driver, their licence and their other spells',
              enabled: !_busy,
              onPressed: () {
                Navigator.of(context).pop();
                Navigator.of(context).push(driverRoute(driverId));
              },
            ),
          ],
          if (_spell.active) ...[
            const SizedBox(height: Gap.xl),
            const SectionHeader(title: 'End the spell'),
            const SizedBox(height: Gap.md),
            _Action(
              icon: LucideIcons.logOut,
              label: 'Take the vehicle back',
              detail: 'Closes the spell as of now',
              destructive: true,
              busy: _busy,
              enabled: !_busy,
              onPressed: _confirmRelease,
            ),
          ],
        ],
      ),
    );
  }
}

/// One pressable line in the sheet; a card rather than a button, because these
/// rows carry a second line and a button's height is fixed by its size.
class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.label,
    required this.detail,
    required this.onPressed,
    this.enabled = true,
    this.busy = false,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final String detail;
  final VoidCallback onPressed;
  final bool enabled;
  final bool busy;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final texts = context.texts;
    final ink = destructive ? context.toneColors(Tone.critical).accent : null;

    return AppCard(
      onTap: enabled ? onPressed : null,
      padding: const EdgeInsets.symmetric(
        horizontal: Gap.md,
        vertical: Gap.md,
      ),
      semanticLabel: '$label. $detail',
      child: Row(
        children: [
          Icon(icon, size: Measure.iconMd, color: ink ?? surfaces.inkMuted),
          const SizedBox(width: Gap.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  busy ? 'Working' : label,
                  style: texts.p.copyWith(
                    fontWeight: FontWeight.w600,
                    color: ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(detail, style: texts.muted, maxLines: 2),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

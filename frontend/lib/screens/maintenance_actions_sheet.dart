import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/app_colors.dart';
import '../config/app_theme.dart';
import '../config/design.dart';
import '../config/formats.dart';
import '../models/maintenance_record.dart';
import '../providers/maintenance_providers.dart';
import '../repositories/api_exception.dart';
import '../widgets/app_card.dart';
import '../widgets/fact_grid.dart';
import '../widgets/notify.dart';
import '../widgets/section_header.dart';
import 'maintenance_form_sheet.dart';

/// What one service record is, and what can be done to it.
///
/// A service has no state to move between and no sub-resource, so this is
/// mostly the record itself, read out: a list row has room for the work, the
/// day, the workshop and the cost, and the rest - the contact, the notes, the
/// plan - belongs here.
Future<void> showMaintenanceActions(
  BuildContext context, {
  required MaintenanceRecord record,
  void Function(MaintenanceRecord? updated)? onDone,
}) {
  return showShadSheet<void>(
    context: context,
    side: Layout.of(context).isCompact
        ? ShadSheetSide.bottom
        : ShadSheetSide.right,
    builder: (sheetContext) =>
        _MaintenanceActions(record: record, onDone: onDone),
  );
}

class _MaintenanceActions extends ConsumerStatefulWidget {
  const _MaintenanceActions({required this.record, this.onDone});

  final MaintenanceRecord record;
  final void Function(MaintenanceRecord? updated)? onDone;

  @override
  ConsumerState<_MaintenanceActions> createState() =>
      _MaintenanceActionsState();
}

class _MaintenanceActionsState extends ConsumerState<_MaintenanceActions> {
  bool _busy = false;

  MaintenanceRecord get _record => widget.record;

  String get _kind => _record.maintenanceType.label.toLowerCase();

  Future<void> _edit() async {
    final vehicleId = _record.vehicleId;
    if (vehicleId == null) {
      return;
    }
    final saved = await showMaintenanceForm(
      context,
      vehicleId: vehicleId,
      vehicleNumber: _record.vehicleNumber,
      record: _record,
    );
    if (!mounted || saved == null) {
      return;
    }
    Navigator.of(context).pop();
    widget.onDone?.call(saved);
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showShadDialog<bool>(
      context: context,
      builder: (dialogContext) => ShadDialog.alert(
        title: Text('Delete this $_kind?'),
        description: const Text(
          'The service leaves the history, and with it the cost and the plan '
          'for the next one. The vehicle keeps the odometer reading it has '
          'now: the backend never winds one back.',
        ),
        actions: [
          ShadButton.outline(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep it'),
          ),
          ShadButton.destructive(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete service'),
          ),
        ],
      ),
    );

    final vehicleId = _record.vehicleId;
    final recordId = _record.id;
    if (confirmed != true || !mounted || vehicleId == null ||
        recordId == null) {
      return;
    }

    setState(() => _busy = true);
    try {
      await ref
          .read(maintenanceListProvider.notifier)
          .delete(vehicleId, recordId);
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop();
      widget.onDone?.call(null);
      showDone(context, 'The $_kind was deleted');
    } on ApiException catch (failure) {
      if (!mounted) {
        return;
      }
      setState(() => _busy = false);
      showFailure(context, failure, whileDoing: 'delete the $_kind');
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = Layout.of(context).isCompact;
    final texts = context.texts;

    return ShadSheet(
      title: Text(_record.maintenanceType.label),
      description: Text(
        '${Fmt.day(_record.serviceDate)}'
        '${_record.vehicleNumber == null ? '' : ' · ${_record.vehicleNumber}'}',
      ),
      constraints: compact ? null : const BoxConstraints(maxWidth: 480),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          FactGrid(
            facts: [
              // No currency symbol: the backend names none anywhere.
              Fact('Cost', _record.cost == null ? null : Fmt.amount(_record.cost)),
              Fact(
                'Odometer',
                _record.odometerReading == null
                    ? null
                    : Fmt.kilometres(_record.odometerReading),
              ),
              Fact('Workshop', _record.workshopName),
              Fact('Contact', _record.workshopContact),
            ],
          ),
          const SizedBox(height: Gap.lg),
          const SectionHeader(title: 'Next service'),
          const SizedBox(height: Gap.sm),
          Text(
            _record.nextServiceDate == null
                ? 'No next service was planned at this one.'
                : 'Planned for ${Fmt.day(_record.nextServiceDate)}. This plan '
                      'stands only while this is the vehicle\'s newest '
                      'service.',
            style: texts.muted,
          ),
          if (_record.notes?.trim().isNotEmpty == true) ...[
            const SizedBox(height: Gap.lg),
            const SectionHeader(title: 'Notes'),
            const SizedBox(height: Gap.sm),
            Text(_record.notes!, style: texts.muted),
          ],
          const SizedBox(height: Gap.xl),
          const SectionHeader(title: 'The record'),
          const SizedBox(height: Gap.md),
          _Action(
            icon: LucideIcons.pencil,
            label: 'Correct the details',
            detail: 'The work, the day, the cost, the plan',
            enabled: !_busy,
            onPressed: _edit,
          ),
          const SizedBox(height: Gap.sm),
          _Action(
            icon: LucideIcons.trash2,
            label: 'Delete service',
            detail: 'The odometer stays where it is',
            destructive: true,
            busy: _busy,
            enabled: !_busy,
            onPressed: _confirmDelete,
          ),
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
    final ink = destructive
        ? context.toneColors(Tone.critical).accent
        : null;

    return AppCard(
      onTap: enabled ? onPressed : null,
      padding: const EdgeInsets.symmetric(
        horizontal: Gap.md,
        vertical: Gap.md,
      ),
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

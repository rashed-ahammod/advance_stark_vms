import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/app_theme.dart';
import '../config/design.dart';
import '../models/driver.dart';
import '../providers/driver_providers.dart';
import '../repositories/api_exception.dart';
import '../widgets/app_card.dart';
import '../widgets/notify.dart';
import '../widgets/section_header.dart';
import '../widgets/status_chip.dart';
import 'driver_form_sheet.dart';

/// Everything that can be done to one driver.
///
/// No transition table here, unlike a vehicle's: the backend keeps none for
/// drivers, so every status is open from every other and the sheet does not
/// have to ask which moves are allowed. It is a plainer screen for a plainer
/// rule, and pretending otherwise would be inventing a constraint.
///
/// What is not open is deleting a driver who holds a vehicle. The backend
/// refuses it and names the vehicle, because the alternative is a vehicle
/// pointing at nobody - and that refusal is shown as it was written.
Future<void> showDriverActions(
  BuildContext context, {
  required Driver driver,
  void Function(Driver? updated)? onDone,
}) {
  return showShadSheet<void>(
    context: context,
    side: Layout.of(context).isCompact
        ? ShadSheetSide.bottom
        : ShadSheetSide.right,
    builder: (sheetContext) => _DriverActions(driver: driver, onDone: onDone),
  );
}

class _DriverActions extends ConsumerStatefulWidget {
  const _DriverActions({required this.driver, this.onDone});

  final Driver driver;
  final void Function(Driver? updated)? onDone;

  @override
  ConsumerState<_DriverActions> createState() => _DriverActionsState();
}

class _DriverActionsState extends ConsumerState<_DriverActions> {
  String? _busy;

  Driver get _driver => widget.driver;

  Future<void> _run(
    String key,
    Future<Driver?> Function() action, {
    required String doing,
    required String done,
  }) async {
    if (_busy != null) {
      return;
    }
    setState(() => _busy = key);
    try {
      final result = await action();
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop();
      widget.onDone?.call(result);
      showDone(context, done);
    } on ApiException catch (failure) {
      if (!mounted) {
        return;
      }
      setState(() => _busy = null);
      showFailure(context, failure, whileDoing: doing);
    }
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showShadDialog<bool>(
      context: context,
      builder: (dialogContext) => ShadDialog.alert(
        title: Text('Delete ${_driver.fullName}?'),
        description: const Text(
          'Their photo goes with them. The spells they drove are kept, with '
          'the name recorded on them, so which vehicles they held is not '
          'erased. A driver holding a vehicle has to be released first.',
        ),
        actions: [
          ShadButton.outline(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep them'),
          ),
          ShadButton.destructive(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete driver'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) {
      return;
    }
    await _run(
      'delete',
      () async {
        await ref.read(driverListProvider.notifier).delete(_driver.id!);
        return null;
      },
      doing: 'delete ${_driver.fullName}',
      done: '${_driver.fullName} deleted',
    );
  }

  @override
  Widget build(BuildContext context) {
    final compact = Layout.of(context).isCompact;
    final others = [
      for (final status in DriverStatus.values)
        if (status != _driver.status) status,
    ];

    return ShadSheet(
      title: Text(_driver.fullName),
      description: Text(_driver.phone),
      constraints: compact ? null : const BoxConstraints(maxWidth: 460),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: StatusChip.driver(_driver.status),
          ),
          const SizedBox(height: Gap.lg),
          const SectionHeader(
            title: 'Set status to',
            subtitle: 'A driver may move between any of these.',
          ),
          const SizedBox(height: Gap.md),
          for (final status in others)
            Padding(
              padding: const EdgeInsets.only(bottom: Gap.sm),
              child: _Action(
                icon: LucideIcons.arrowRight,
                label: status.label,
                detail: status == DriverStatus.active
                    ? 'Can be given a vehicle'
                    : 'Cannot be given a vehicle while in this state',
                busy: _busy == 'status-${status.wire}',
                enabled: _busy == null,
                onPressed: () => _run(
                  'status-${status.wire}',
                  () => ref
                      .read(driverListProvider.notifier)
                      .changeStatus(_driver, status),
                  doing: 'set ${_driver.fullName} to ${status.label}',
                  done: '${_driver.fullName} is now ${status.label}',
                ),
              ),
            ),
          const SizedBox(height: Gap.xl),
          const SectionHeader(title: 'Details'),
          const SizedBox(height: Gap.md),
          _Action(
            icon: LucideIcons.pencil,
            label: 'Edit details',
            detail: 'Name, phone, licence, dates',
            enabled: _busy == null,
            onPressed: () async {
              final saved = await showDriverForm(
                this.context,
                driver: _driver,
              );
              if (!mounted || saved == null) {
                return;
              }
              Navigator.of(this.context).pop();
              widget.onDone?.call(saved);
            },
          ),
          const SizedBox(height: Gap.sm),
          _Action(
            icon: LucideIcons.trash2,
            label: 'Delete driver',
            detail: 'Their spells in the history are kept',
            destructive: true,
            busy: _busy == 'delete',
            enabled: _busy == null,
            onPressed: _confirmDelete,
          ),
        ],
      ),
    );
  }
}

/// One pressable line in the sheet. A card rather than a button, because these
/// rows carry a second line and a button's height is fixed by its size.
class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.detail,
    this.busy = false,
    this.enabled = true,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final String? detail;
  final VoidCallback onPressed;
  final bool busy;
  final bool enabled;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final texts = context.texts;
    final colour = destructive
        ? ShadTheme.of(context).colorScheme.destructive
        : surfaces.ink;
    final foreground = enabled ? colour : surfaces.inkFaint;

    return AppCard(
      onTap: enabled && !busy ? onPressed : null,
      padding: const EdgeInsets.symmetric(
        horizontal: Gap.md,
        vertical: Gap.md,
      ),
      semanticLabel: detail == null ? label : '$label. $detail',
      child: Row(
        children: [
          Icon(
            busy ? LucideIcons.loader : icon,
            size: Measure.iconMd,
            color: foreground,
          ),
          const SizedBox(width: Gap.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: texts.p.copyWith(
                    fontWeight: FontWeight.w500,
                    color: foreground,
                  ),
                ),
                if (detail case final line?) ...[
                  const SizedBox(height: 2),
                  Text(
                    line,
                    style: texts.muted.copyWith(
                      color: enabled ? surfaces.inkMuted : surfaces.inkFaint,
                    ),
                    maxLines: 2,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

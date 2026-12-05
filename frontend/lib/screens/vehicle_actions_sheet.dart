import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/app_theme.dart';
import '../config/design.dart';
import '../models/vehicle.dart';
import '../providers/vehicle_providers.dart';
import '../repositories/api_exception.dart';
import '../widgets/app_card.dart';
import '../widgets/loading_skeletons.dart';
import '../widgets/notify.dart';
import '../widgets/section_header.dart';
import '../widgets/status_chip.dart';
import 'driver_picker_sheet.dart';
import 'vehicle_form_sheet.dart';

/// Everything that can be done to one vehicle, in one place.
///
/// The status moves are not a fixed list: `GET /api/vehicles/{id}/status`
/// returns the backend's own `allowedTransitions`, so the sheet offers exactly
/// the moves that will be accepted. A copy of that table in the client would
/// be a menu that keeps offering a move the server has stopped allowing.
///
/// The one rule the table does not express is that a vehicle needs a driver
/// before it can go on the road. The same response carries `driverAssigned`
/// for precisely that, so "In use" is offered but held shut with the reason on
/// it, rather than sent and refused.
/// [onDone] is told what happened, with the vehicle as the server returned it,
/// or null when it was deleted. The list repaints itself through its own
/// notifier; this is for a screen that is showing the same vehicle from
/// another request - its overview - and would otherwise keep showing the
/// status it had a moment ago.
Future<void> showVehicleActions(
  BuildContext context, {
  required Vehicle vehicle,
  void Function(Vehicle? updated)? onDone,
}) {
  return showShadSheet<void>(
    context: context,
    side: Layout.of(context).isCompact
        ? ShadSheetSide.bottom
        : ShadSheetSide.right,
    builder: (sheetContext) =>
        _VehicleActions(vehicle: vehicle, onDone: onDone),
  );
}

class _VehicleActions extends ConsumerStatefulWidget {
  const _VehicleActions({required this.vehicle, this.onDone});

  final Vehicle vehicle;
  final void Function(Vehicle? updated)? onDone;

  @override
  ConsumerState<_VehicleActions> createState() => _VehicleActionsState();
}

class _VehicleActionsState extends ConsumerState<_VehicleActions> {
  /// Which action is running, so only the one pressed shows that it is busy
  /// and nothing else can be pressed underneath it.
  String? _busy;

  Vehicle get _vehicle => widget.vehicle;

  /// Runs one action, reports it, and closes the sheet when it worked.
  ///
  /// A failure keeps the sheet open: the message is about what was just tried,
  /// and closing would take away the context for it.
  Future<void> _run(
    String key,
    Future<Vehicle?> Function() action, {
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

  Future<void> _assign() async {
    final driver = await pickDriver(
      context,
      vehicleNumber: _vehicle.vehicleNumber,
    );
    final driverId = driver?.id;
    if (driver == null || driverId == null || !mounted) {
      return;
    }
    await _run(
      'assign',
      () => ref
          .read(vehicleListProvider.notifier)
          .assignDriver(_vehicle.id!, driverId),
      doing: 'assign ${driver.fullName}',
      done: '${driver.fullName} now holds ${_vehicle.vehicleNumber}',
    );
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showShadDialog<bool>(
      context: context,
      builder: (dialogContext) => ShadDialog.alert(
        title: Text('Delete ${_vehicle.vehicleNumber}?'),
        description: const Text(
          'Its papers, its service history and its photo go with it. The past '
          'spells it was driven for are kept, without the vehicle attached. '
          'This cannot be undone.',
        ),
        actions: [
          ShadButton.outline(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep it'),
          ),
          ShadButton.destructive(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete vehicle'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) {
      return;
    }
    await _run(
      'delete',
      // Null: there is no vehicle to go back to.
      () async {
        await ref.read(vehicleListProvider.notifier).delete(_vehicle.id!);
        return null;
      },
      doing: 'delete ${_vehicle.vehicleNumber}',
      done: '${_vehicle.vehicleNumber} deleted',
    );
  }

  @override
  Widget build(BuildContext context) {
    final compact = Layout.of(context).isCompact;
    final transitions = ref.watch(vehicleStatusInfoProvider(_vehicle.id!));

    return ShadSheet(
      title: Text(_vehicle.vehicleNumber),
      description: Text('${_vehicle.displayName} · ${_vehicle.vehicleType.label}'),
      constraints: compact ? null : const BoxConstraints(maxWidth: 460),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: StatusChip.vehicle(_vehicle.status),
          ),
          const SizedBox(height: Gap.lg),
          const SectionHeader(
            title: 'Move it to',
            subtitle: 'Only the moves the server allows from here.',
          ),
          const SizedBox(height: Gap.md),
          switch (transitions) {
            AsyncData(:final value) => _Transitions(
              info: value,
              busy: _busy,
              onMove: (status) => _run(
                'status-${status.wire}',
                () => ref
                    .read(vehicleListProvider.notifier)
                    .changeStatus(_vehicle.id!, status),
                doing: 'set ${_vehicle.vehicleNumber} to ${status.label}',
                done: '${_vehicle.vehicleNumber} is now ${status.label}',
              ),
            ),
            AsyncError(:final error) => _Unavailable(
              message: error is ApiException
                  ? error.message
                  : 'The allowed moves could not be loaded.',
              onRetry: () =>
                  ref.invalidate(vehicleStatusInfoProvider(_vehicle.id!)),
            ),
            _ => const Row(
              children: [
                SkeletonBox(width: 104, height: 34, radius: Corner.control),
                SizedBox(width: Gap.sm),
                SkeletonBox(width: 124, height: 34, radius: Corner.control),
              ],
            ),
          },
          const SizedBox(height: Gap.xl),
          const SectionHeader(title: 'Driver'),
          const SizedBox(height: Gap.md),
          _Action(
            icon: _vehicle.hasAssignedDriver
                ? LucideIcons.userPen
                : LucideIcons.userPlus,
            label: _vehicle.hasAssignedDriver
                ? 'Change driver'
                : 'Assign a driver',
            detail: _vehicle.hasAssignedDriver
                ? 'Now held by ${_vehicle.driverName}'
                : 'Nobody is assigned',
            busy: _busy == 'assign',
            enabled: _busy == null,
            onPressed: _assign,
          ),
          if (_vehicle.hasAssignedDriver) ...[
            const SizedBox(height: Gap.sm),
            _Action(
              icon: LucideIcons.userMinus,
              label: 'Release the driver',
              detail: 'Closes their current spell with this vehicle',
              busy: _busy == 'release',
              enabled: _busy == null,
              onPressed: () => _run(
                'release',
                () => ref
                    .read(vehicleListProvider.notifier)
                    .unassignDriver(_vehicle.id!),
                doing: 'release the driver',
                done: '${_vehicle.vehicleNumber} has no driver now',
              ),
            ),
          ],
          const SizedBox(height: Gap.xl),
          const SectionHeader(title: 'Details'),
          const SizedBox(height: Gap.md),
          _Action(
            icon: LucideIcons.pencil,
            label: 'Edit details',
            detail: 'Number, type, brand, readings',
            enabled: _busy == null,
            // The form opens on top of the sheet rather than replacing it, so
            // cancelling it comes back here instead of back to the list, and
            // nothing is closed until something has actually been saved.
            onPressed: () async {
              // `this.context` rather than the builder's: the analyser can
              // only tie a `mounted` check to the state's own context.
              final saved = await showVehicleForm(
                this.context,
                vehicle: _vehicle,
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
            label: 'Delete vehicle',
            detail: 'With its papers and service history',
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

/// The moves the backend says are open, and the one it would refuse.
class _Transitions extends StatelessWidget {
  const _Transitions({
    required this.info,
    required this.busy,
    required this.onMove,
  });

  final VehicleStatusInfo info;
  final String? busy;
  final ValueChanged<VehicleStatus> onMove;

  @override
  Widget build(BuildContext context) {
    if (info.allowedTransitions.isEmpty) {
      return Text(
        'There is nowhere to move this vehicle from ${info.status.label}.',
        style: context.texts.muted,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final status in info.allowedTransitions)
          Padding(
            padding: const EdgeInsets.only(bottom: Gap.sm),
            child: _TransitionButton(
              status: status,
              // The table allows it; the driver requirement is separate, and
              // is the one refusal worth saying before it happens.
              blockedReason: status == VehicleStatus.inUse && !info.driverAssigned
                  ? 'Needs an assigned driver first'
                  : null,
              busy: busy == 'status-${status.wire}',
              enabled: busy == null,
              onPressed: () => onMove(status),
            ),
          ),
      ],
    );
  }
}

class _TransitionButton extends StatelessWidget {
  const _TransitionButton({
    required this.status,
    required this.blockedReason,
    required this.busy,
    required this.enabled,
    required this.onPressed,
  });

  final VehicleStatus status;
  final String? blockedReason;
  final bool busy;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final blocked = blockedReason != null;

    return _Action(
      icon: blocked ? LucideIcons.lock : LucideIcons.arrowRight,
      label: status.label,
      detail: blockedReason ?? 'Allowed from here',
      busy: busy,
      enabled: enabled && !blocked,
      onPressed: onPressed,
    );
  }
}

/// One pressable line in the sheet.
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
      // Not a button: a button's height is fixed by its size, and these rows
      // carry a second line - the reason a move is shut, or who holds the
      // vehicle - which that height cuts off.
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

/// When the allowed moves could not be fetched. The rest of the sheet still
/// works, so this replaces only that section.
class _Unavailable extends StatelessWidget {
  const _Unavailable({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(message, style: context.texts.muted),
        const SizedBox(height: Gap.sm),
        ShadButton.outline(
          size: ShadButtonSize.sm,
          onPressed: onRetry,
          child: const Text('Try again'),
        ),
      ],
    );
  }
}

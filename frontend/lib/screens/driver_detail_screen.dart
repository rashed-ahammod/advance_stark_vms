import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/app_theme.dart';
import '../config/design.dart';
import '../config/destinations.dart';
import '../config/formats.dart';
import '../models/driver.dart';
import '../models/driver_assignment.dart';
import '../models/expiry_status.dart';
import '../models/vehicle.dart';
import '../providers/assignment_providers.dart';
import '../providers/driver_providers.dart';
import '../providers/navigation_providers.dart';
import '../providers/photo_providers.dart';
import '../repositories/api_exception.dart';
import '../widgets/app_avatar.dart';
import '../widgets/app_card.dart';
import '../widgets/app_page.dart';
import '../widgets/countdown_badge.dart';
import '../widgets/error_view.dart';
import '../widgets/fact_grid.dart';
import '../widgets/loading_skeletons.dart';
import '../widgets/section_header.dart';
import '../widgets/status_chip.dart';
import '../widgets/vehicle_row.dart' show VehicleTypeIcon;
import 'driver_actions_sheet.dart';

/// One driver's own screen.
///
/// Three requests, not one: there is no overview endpoint for a driver, so the
/// page asks for the driver, the vehicle they hold and their spells, and shows
/// each as it arrives. They are independent on purpose - a failure fetching
/// the history does not hide the licence, which is the fact somebody opened
/// this page to check.
///
/// It would have been easy to pretend otherwise and gate the whole page on all
/// three, but that trades three partial answers for one empty screen.
class DriverDetailScreen extends ConsumerWidget {
  const DriverDetailScreen({
    required this.driverId,
    super.key,
    this.onClose,
    this.onDeleted,
  });

  final int driverId;
  final VoidCallback? onClose;
  final VoidCallback? onDeleted;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final driver = ref.watch(driverProvider(driverId));

    return AppPage(
      title: switch (driver) {
        AsyncData(:final value) => value.fullName,
        _ => 'Driver',
      },
      subtitle: switch (driver) {
        AsyncData(:final value) => _subtitle(value),
        AsyncError() => 'This driver could not be loaded',
        _ => 'Loading',
      },
      actions: [
        if (onClose != null)
          ShadButton.ghost(
            onPressed: onClose,
            leading: const Icon(LucideIcons.x, size: Measure.iconSm),
            child: const Text('Close'),
          ),
        ShadButton.outline(
          onPressed: () => ref.refreshDriver(driverId),
          leading: const Icon(LucideIcons.refreshCw, size: Measure.iconSm),
          child: const Text('Refresh'),
        ),
        if (driver.value case final value?)
          ShadButton(
            onPressed: () => showDriverActions(
              context,
              driver: value,
              onDone: (updated) {
                if (updated == null) {
                  onDeleted?.call();
                  return;
                }
                ref.refreshDriver(driverId);
              },
            ),
            leading: const Icon(LucideIcons.settings2, size: Measure.iconSm),
            child: const Text('Actions'),
          ),
      ],
      child: switch (driver) {
        AsyncData(:final value) => _Body(driver: value),
        AsyncError(:final error) => AppCard(
          child: ErrorView(
            failure: error is ApiException
                ? error
                : ApiException(message: error.toString()),
            onRetry: () => ref.refreshDriver(driverId),
          ),
        ),
        _ => const _DetailSkeleton(),
      },
    );
  }

  static String _subtitle(Driver driver) {
    final licence = switch (driver.licenceExpiryStatus) {
      null => 'no licence expiry on file',
      DocumentExpiryStatus.noExpiry => 'licence with no expiry date',
      final status => 'licence ${status.label.toLowerCase()}',
    };
    return '${driver.status.label} · $licence';
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.driver});

  final Driver driver;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);

    final left = <Widget>[
      _IdentityCard(driver: driver),
      const SizedBox(height: Gap.lg),
      _SpellsCard(driverId: driver.id!),
    ];
    final right = <Widget>[
      _LicenceCard(driver: driver),
      const SizedBox(height: Gap.lg),
      _VehicleCard(driverId: driver.id!),
    ];

    if (layout.hasRoomForDetail) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: left,
            ),
          ),
          const SizedBox(width: Gap.lg),
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: right,
            ),
          ),
        ],
      );
    }

    // Stacked, with the licence and the vehicle first: they are what somebody
    // opening a driver is usually checking.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...right,
        const SizedBox(height: Gap.lg),
        ...left,
      ],
    );
  }
}

class _IdentityCard extends ConsumerWidget {
  const _IdentityCard({required this.driver});

  final Driver driver;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Asked for only when the driver says they have one, and keyed by when it
    // was last replaced.
    final photo = driver.hasPhoto
        ? ref.watch(
            driverPhotoProvider(PhotoRef(driver.id!, driver.photoUpdatedAt)),
          )
        : null;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppAvatar(
                name: driver.fullName,
                size: 64,
                image: photo?.value == null
                    ? null
                    : MemoryImage(photo!.value!),
              ),
              const SizedBox(width: Gap.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      driver.fullName,
                      style: context.texts.h3,
                      maxLines: 2,
                    ),
                    const SizedBox(height: Gap.xs),
                    Text(
                      driver.phone,
                      style: context.texts.muted.copyWith(
                        fontFeatures: AppTheme.numericFeatures,
                      ),
                    ),
                  ],
                ),
              ),
              StatusChip.driver(driver.status),
            ],
          ),
          const SizedBox(height: Gap.lg),
          FactGrid(
            facts: [
              Fact('National ID', driver.nationalId),
              Fact('Email', driver.email),
              Fact('Date of birth', Fmt.day(driver.dateOfBirth)),
              Fact('Joined', Fmt.day(driver.joiningDate)),
              Fact('Address', driver.address),
              Fact('Added', Fmt.day(driver.createdAt)),
            ],
          ),
        ],
      ),
    );
  }
}

/// The licence, given a card of its own.
///
/// It is the one fact that decides whether this driver can be given a vehicle:
/// the backend refuses an assignment outright when it has lapsed, and lets one
/// through when it is merely expiring soon. Both of those are said here, in
/// those terms, rather than left for the reader to work out from a date.
class _LicenceCard extends StatelessWidget {
  const _LicenceCard({required this.driver});

  final Driver driver;

  @override
  Widget build(BuildContext context) {
    final status = driver.licenceExpiryStatus;
    final lapsed = status == DocumentExpiryStatus.expired;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionHeader(title: 'Licence'),
          const SizedBox(height: Gap.lg),
          FactGrid(
            facts: [
              Fact('Number', driver.licenceNumber),
              Fact('Expires', Fmt.day(driver.licenceExpiryDate)),
            ],
          ),
          if (status != null) ...[
            const SizedBox(height: Gap.md),
            Align(
              alignment: Alignment.centerLeft,
              child: CountdownBadge(
                status: status,
                days: driver.daysUntilLicenceExpiry,
              ),
            ),
          ],
          const SizedBox(height: Gap.md),
          Text(
            lapsed
                ? 'A lapsed licence cannot be given a vehicle. The server '
                      'refuses the assignment, not just this screen.'
                : driver.status == DriverStatus.active
                ? 'This driver can be given a vehicle.'
                : 'Only an active driver can be given a vehicle.',
            style: context.texts.muted,
          ),
        ],
      ),
    );
  }
}

/// The vehicle this driver holds.
///
/// Its own request, and its own three answers: one vehicle, nobody - which the
/// endpoint says with `204 No Content` rather than an error - or a failure.
class _VehicleCard extends ConsumerWidget {
  const _VehicleCard({required this.driverId});

  final int driverId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vehicle = ref.watch(driverVehicleProvider(driverId));

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionHeader(title: 'Vehicle'),
          const SizedBox(height: Gap.lg),
          switch (vehicle) {
            AsyncData(value: final held?) => _HeldVehicle(vehicle: held),
            AsyncData() => Text(
              'This driver is not holding a vehicle.',
              style: context.texts.muted,
            ),
            AsyncError(:final error) => _Unavailable(
              message: error is ApiException
                  ? error.message
                  : 'The vehicle could not be read.',
              onRetry: () => ref.invalidate(driverVehicleProvider(driverId)),
            ),
            _ => const SkeletonBox(height: 44, radius: Corner.control),
          },
        ],
      ),
    );
  }
}

class _HeldVehicle extends StatelessWidget {
  const _HeldVehicle({required this.vehicle});

  final Vehicle vehicle;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;

    return Row(
      children: [
        Icon(
          vehicle.vehicleType.icon,
          size: Measure.iconMd,
          color: surfaces.inkMuted,
        ),
        const SizedBox(width: Gap.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                vehicle.vehicleNumber,
                style: context.texts.p.copyWith(fontWeight: FontWeight.w600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                '${vehicle.displayName} · ${vehicle.vehicleType.label}',
                style: context.texts.muted,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        const SizedBox(width: Gap.sm),
        StatusChip.vehicle(vehicle.status, dense: true),
      ],
    );
  }
}

/// Which vehicles this driver has held, newest first.
class _SpellsCard extends ConsumerWidget {
  const _SpellsCard({required this.driverId});

  final int driverId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final spells = ref.watch(driverSpellsProvider(driverId));

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            title: 'Spells',
            count: spells.value?.totalElements,
            subtitle: 'Which vehicles this driver has held, newest first.',
          ),
          const SizedBox(height: Gap.lg),
          switch (spells) {
            AsyncData(:final value) when value.isEmpty => Text(
              'No spell has been recorded for this driver.',
              style: context.texts.muted,
            ),
            AsyncData(:final value) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final spell in value.content) _SpellRow(spell: spell),
                const SizedBox(height: Gap.sm),
                Align(
                  alignment: Alignment.centerLeft,
                  // This card shows one page of spells. The rest - and every
                  // way of narrowing them - is the assignment history, which
                  // this narrows to one driver.
                  child: ShadButton.ghost(
                    onPressed: () {
                      ref.read(assignmentQueryProvider.notifier)
                        ..setDriver(driverId)
                        ..setVehicle(null)
                        ..setActive(null);
                      goToSection(context, ref, AppSection.assignments);
                    },
                    trailing: const Icon(
                      LucideIcons.arrowRight,
                      size: Measure.iconSm,
                    ),
                    child: Text(
                      value.hasNext
                          ? 'See every spell'
                          : 'See these in the history',
                    ),
                  ),
                ),
              ],
            ),
            AsyncError(:final error) => _Unavailable(
              message: error is ApiException
                  ? error.message
                  : 'The spells could not be read.',
              onRetry: () => ref.invalidate(driverSpellsProvider(driverId)),
            ),
            _ => const ListSkeleton(rows: 3, hasLeading: false),
          },
        ],
      ),
    );
  }
}

class _SpellRow extends StatelessWidget {
  const _SpellRow({required this.spell});

  final DriverAssignment spell;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;

    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.md),
      child: Row(
        children: [
          Icon(
            spell.active ? LucideIcons.play : LucideIcons.check,
            size: Measure.iconSm,
            color: surfaces.inkMuted,
          ),
          const SizedBox(width: Gap.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  spell.vehicleNumber,
                  style: context.texts.small.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  // The server counted the days, as it counts every other day
                  // figure in this app.
                  spell.active
                      ? 'Since ${Fmt.day(spell.assignedAt)} · '
                            '${Fmt.count(spell.days)} '
                            '${spell.days == 1 ? 'day' : 'days'}'
                      : '${Fmt.day(spell.assignedAt)} - '
                            '${Fmt.day(spell.releasedAt)} · '
                            '${Fmt.count(spell.days)} '
                            '${spell.days == 1 ? 'day' : 'days'}',
                  style: context.texts.muted.copyWith(
                    fontFeatures: AppTheme.numericFeatures,
                  ),
                  maxLines: 2,
                ),
              ],
            ),
          ),
          if (spell.active) ...[
            const SizedBox(width: Gap.sm),
            const _OpenChip(),
          ],
        ],
      ),
    );
  }
}

class _OpenChip extends StatelessWidget {
  const _OpenChip();

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: surfaces.sunken,
        borderRadius: Corner.chip,
        border: Border.all(color: surfaces.border),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Gap.sm, vertical: 2),
        child: Text(
          'Open',
          style: context.texts.muted.copyWith(color: surfaces.inkMuted),
        ),
      ),
    );
  }
}

/// When one of the page's three requests fails. It replaces only its own
/// section, because the other two answers are still good.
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

class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton();

  @override
  Widget build(BuildContext context) {
    return const LoadingSkeleton(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SkeletonBox(height: 180, radius: Corner.card),
          SizedBox(height: Gap.lg),
          SkeletonBox(height: 160, radius: Corner.card),
          SizedBox(height: Gap.lg),
          SkeletonBox(height: 200, radius: Corner.card),
        ],
      ),
    );
  }
}

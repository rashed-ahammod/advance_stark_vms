import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/app_colors.dart';
import '../config/app_theme.dart';
import '../config/design.dart';
import '../config/destinations.dart';
import '../config/formats.dart';
import '../models/expiry_status.dart';
import '../models/vehicle_document.dart';
import '../models/vehicle_overview.dart';
import '../providers/assignment_providers.dart';
import '../providers/document_providers.dart';
import '../providers/maintenance_providers.dart';
import '../providers/navigation_providers.dart';
import '../providers/photo_providers.dart';
import '../providers/vehicle_overview_providers.dart';
import '../repositories/api_exception.dart';
import '../widgets/alert_row.dart';
import '../widgets/app_avatar.dart';
import '../widgets/app_card.dart';
import '../widgets/app_page.dart';
import '../widgets/countdown_badge.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_view.dart';
import '../widgets/fact_grid.dart';
import '../widgets/loading_skeletons.dart';
import '../widgets/section_header.dart';
import '../widgets/status_chip.dart';
import '../widgets/vehicle_photo.dart';
import 'vehicle_actions_sheet.dart';

/// One vehicle's own screen.
///
/// Everything on it comes from `GET /api/vehicles/{id}/overview`: the vehicle,
/// its driver, its papers, its services, its spells and its alerts, all
/// counted by the server against one day, which the page names. Six separate
/// requests would arrive one at a time and could each have a different idea of
/// what today is - a paper reported as valid beside an alert saying it lapsed.
///
/// Nothing here recounts anything. The buckets, the day counts and the
/// "next to expire" paper are the server's, produced by the same code the
/// dedicated endpoints use.
class VehicleOverviewScreen extends ConsumerWidget {
  const VehicleOverviewScreen({
    required this.vehicleId,
    super.key,
    this.onClose,
    this.onDeleted,
  });

  final int vehicleId;

  /// Shown as a back or close control when there is one to show: a pushed page
  /// has the navigator's, a detail pane beside the list needs its own.
  final VoidCallback? onClose;

  /// Called once the vehicle no longer exists, so whoever opened this screen
  /// can stop showing it.
  final VoidCallback? onDeleted;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overview = ref.watch(vehicleOverviewProvider(vehicleId));

    return AppPage(
      title: switch (overview) {
        AsyncData(:final value) => value.vehicle.vehicleNumber,
        _ => 'Vehicle',
      },
      subtitle: switch (overview) {
        AsyncData(:final value) =>
          '${value.vehicle.displayName} · as counted on '
              '${Fmt.longDay(value.asOf)}',
        AsyncError() => 'This vehicle could not be loaded',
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
          onPressed: () => ref.invalidate(vehicleOverviewProvider(vehicleId)),
          leading: const Icon(LucideIcons.refreshCw, size: Measure.iconSm),
          child: const Text('Refresh'),
        ),
        if (overview.value case final value?)
          ShadButton(
            onPressed: () => showVehicleActions(
              context,
              vehicle: value.vehicle,
              onDone: (updated) {
                if (updated == null) {
                  onDeleted?.call();
                  return;
                }
                // The overview is a second request about the same vehicle, so
                // it has to be told; the list repaints itself.
                ref.invalidate(vehicleOverviewProvider(vehicleId));
              },
            ),
            leading: const Icon(LucideIcons.settings2, size: Measure.iconSm),
            child: const Text('Actions'),
          ),
      ],
      child: switch (overview) {
        AsyncData(:final value) => _Body(overview: value),
        AsyncError(:final error) => AppCard(
          child: ErrorView(
            failure: error is ApiException
                ? error
                : ApiException(message: error.toString()),
            onRetry: () => ref.invalidate(vehicleOverviewProvider(vehicleId)),
          ),
        ),
        _ => const _OverviewSkeleton(),
      },
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.overview});

  final VehicleOverview overview;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);

    final left = <Widget>[
      _IdentityCard(overview: overview),
      const SizedBox(height: Gap.lg),
      _PapersCard(
        documents: overview.documents,
        vehicleId: overview.vehicle.id,
      ),
      const SizedBox(height: Gap.lg),
      _ServiceCard(
        maintenance: overview.maintenance,
        vehicleId: overview.vehicle.id,
      ),
    ];

    final right = <Widget>[
      _AttentionCard(overview: overview),
      const SizedBox(height: Gap.lg),
      _DriverCard(overview: overview, vehicleId: overview.vehicle.id),
    ];

    // Side by side only where there is room for two readable columns; below
    // that the order is what matters, and what needs doing comes first.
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        right.first,
        const SizedBox(height: Gap.lg),
        ...left,
        const SizedBox(height: Gap.lg),
        right.last,
      ],
    );
  }
}

/// The photo, the status and the recorded facts.
class _IdentityCard extends ConsumerWidget {
  const _IdentityCard({required this.overview});

  final VehicleOverview overview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vehicle = overview.vehicle;
    // Asked for only when the vehicle says it has one, and keyed by when it
    // was last replaced so a new photo is a new request.
    final photo = vehicle.hasPhoto
        ? ref.watch(
            vehiclePhotoProvider(
              PhotoRef(vehicle.id!, vehicle.photoUpdatedAt),
            ),
          )
        : null;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          VehiclePhoto(
            type: vehicle.vehicleType,
            bytes: photo?.value,
            loading: photo?.isLoading ?? false,
            failed: photo?.hasError ?? false,
          ),
          const SizedBox(height: Gap.lg),
          Row(
            children: [
              Expanded(
                child: Text(
                  vehicle.displayName,
                  style: context.texts.h3,
                  maxLines: 2,
                ),
              ),
              const SizedBox(width: Gap.sm),
              StatusChip.vehicle(vehicle.status),
            ],
          ),
          const SizedBox(height: Gap.lg),
          FactGrid(
            facts: [
              Fact('Type', vehicle.vehicleType.label),
              Fact('Fuel', vehicle.fuelType?.label),
              Fact('Year', vehicle.manufacturingYear?.toString()),
              Fact('Colour', vehicle.color),
              Fact('Seats', vehicle.seatingCapacity?.toString()),
              Fact(
                'Odometer',
                vehicle.currentOdometer == null
                    ? null
                    : Fmt.kilometres(vehicle.currentOdometer),
              ),
              Fact('Added', Fmt.day(vehicle.createdAt)),
              Fact('Last changed', Fmt.day(vehicle.updatedAt)),
            ],
          ),
        ],
      ),
    );
  }
}

/// What needs doing, worst first - the vehicle's own share of the fleet feed.
class _AttentionCard extends StatelessWidget {
  const _AttentionCard({required this.overview});

  final VehicleOverview overview;

  @override
  Widget build(BuildContext context) {
    final alerts = overview.alerts;

    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(Gap.lg),
            child: SectionHeader(
              title: 'Needs attention',
              count: alerts.isEmpty ? null : alerts.length,
              subtitle: alerts.isEmpty
                  ? null
                  : 'The same alerts the fleet feed reports, worst first.',
            ),
          ),
          if (alerts.isEmpty)
            const Padding(
              padding: EdgeInsets.only(bottom: Gap.lg),
              child: EmptyState(
                title: 'Nothing outstanding',
                message:
                    'No paper, licence or service on this vehicle is overdue '
                    'or due soon.',
                icon: LucideIcons.circleCheck,
              ),
            )
          else
            for (final alert in alerts)
              AlertRow(
                alert: alert,
                // The page is already the vehicle; the driver is still named,
                // because a licence alert is about a person.
                includeVehicle: false,
              ),
        ],
      ),
    );
  }
}

/// The papers in force, and the one to renew first.
class _PapersCard extends ConsumerWidget {
  const _PapersCard({required this.documents, this.vehicleId});

  final DocumentOverview documents;

  /// Null only for a vehicle with no id, which the server never sends; it is
  /// nullable because the model's id is.
  final int? vehicleId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final next = documents.nextToExpire;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            title: 'Papers',
            count: documents.total,
            subtitle:
                'In force now. A renewed paper moves to the archive, where '
                '${Fmt.count(documents.archived)} '
                '${documents.archived == 1 ? 'is' : 'are'} kept.',
          ),
          const SizedBox(height: Gap.lg),
          if (documents.total == 0)
            Text(
              'No papers have been recorded for this vehicle.',
              style: context.texts.muted,
            )
          else ...[
            // Counted rows rather than a stacked bar: the four buckets would
            // put green next to amber, the one pair a red-green colourblind
            // reader cannot separate.
            _BucketRow(
              status: DocumentExpiryStatus.expired,
              count: documents.expired,
            ),
            _BucketRow(
              status: DocumentExpiryStatus.expiringSoon,
              count: documents.expiringSoon,
              note: 'within ${Fmt.window(documents.warningDays)}',
            ),
            _BucketRow(
              status: DocumentExpiryStatus.valid,
              count: documents.valid,
            ),
            _BucketRow(
              status: DocumentExpiryStatus.noExpiry,
              count: documents.noExpiry,
            ),
          ],
          if (next != null) ...[
            const SizedBox(height: Gap.lg),
            _NextPaper(document: next),
          ],
          if (vehicleId case final id?) ...[
            const SizedBox(height: Gap.lg),
            Align(
              alignment: Alignment.centerLeft,
              // The counts are a summary; the papers themselves live on the
              // documents screen, which this narrows to one vehicle rather
              // than drawing a second list here that would have to be kept in
              // step with it.
              child: ShadButton.ghost(
                onPressed: () {
                  ref.read(documentQueryProvider.notifier)
                    ..setVehicle(id)
                    ..setArchived(false);
                  goToSection(context, ref, AppSection.documents);
                },
                trailing: const Icon(
                  LucideIcons.arrowRight,
                  size: Measure.iconSm,
                ),
                child: Text(
                  documents.total == 0 ? 'Add a paper' : 'See the papers',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _BucketRow extends StatelessWidget {
  const _BucketRow({required this.status, required this.count, this.note});

  final DocumentExpiryStatus status;
  final int count;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;

    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.sm),
      child: Row(
        children: [
          StatusChip.expiry(status, dense: true),
          if (note case final line?) ...[
            const SizedBox(width: Gap.sm),
            Expanded(
              child: Text(
                line,
                style: context.texts.muted,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ] else
            const Spacer(),
          const SizedBox(width: Gap.sm),
          Text(
            Fmt.count(count),
            style: context.texts.p.copyWith(
              fontWeight: FontWeight.w600,
              fontFeatures: AppTheme.numericFeatures,
              color: count == 0 ? surfaces.inkFaint : surfaces.ink,
            ),
          ),
        ],
      ),
    );
  }
}

/// The soonest paper to lapse, expired ones included - which is the backend's
/// own choice of what a screen puts at the top, and why a lapsed paper beats
/// one lapsing next week.
class _NextPaper extends StatelessWidget {
  const _NextPaper({required this.document});

  final VehicleDocument document;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final tone = document.expiryStatus.tone;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: surfaces.sunken,
        borderRadius: Corner.control,
        border: Border.all(color: context.toneColors(tone).border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(Gap.md),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Renew first: ${document.documentType.label}',
                    style: context.texts.small.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    Fmt.day(document.expiryDate),
                    style: context.texts.muted.copyWith(
                      fontFeatures: AppTheme.numericFeatures,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: Gap.sm),
            CountdownBadge(
              status: document.expiryStatus,
              days: document.daysUntilExpiry,
              dense: true,
            ),
          ],
        ),
      ),
    );
  }
}

/// The service history's shape: how many, how much, the last one and the plan
/// it left behind.
class _ServiceCard extends ConsumerWidget {
  const _ServiceCard({required this.maintenance, this.vehicleId});

  final MaintenanceOverview maintenance;

  /// Nullable only because the model's id is; the server always sends one.
  final int? vehicleId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final last = maintenance.lastService;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            title: 'Services',
            count: maintenance.totalRecords,
            subtitle: maintenance.totalRecords == 0
                ? null
                // No currency: the backend names none, and printing one would
                // turn an assumption into a fact on the screen.
                : 'Recorded cost, all time: ${Fmt.amount(maintenance.totalCost)}',
          ),
          const SizedBox(height: Gap.lg),
          if (last == null)
            Text(
              'This vehicle has never been serviced, or no service has been '
              'recorded.',
              style: context.texts.muted,
            )
          else
            FactGrid(
              facts: [
                Fact('Last service', last.maintenanceType.label),
                Fact('On', Fmt.day(last.serviceDate)),
                Fact('Workshop', last.workshopName),
                Fact(
                  'At odometer',
                  last.odometerReading == null
                      ? null
                      : Fmt.kilometres(last.odometerReading),
                ),
              ],
            ),
          if (maintenance.nextServiceDate != null) ...[
            const SizedBox(height: Gap.lg),
            _NextService(maintenance: maintenance),
          ],
          if (vehicleId case final id?) ...[
            const SizedBox(height: Gap.lg),
            Align(
              alignment: Alignment.centerLeft,
              // The card is a summary; the history itself lives on the
              // maintenance screen, which this narrows to one vehicle rather
              // than drawing a second list that would have to be kept in step.
              child: ShadButton.ghost(
                onPressed: () {
                  ref
                      .read(maintenanceQueryProvider.notifier)
                      .setVehicle(id);
                  goToSection(context, ref, AppSection.maintenance);
                },
                trailing: const Icon(
                  LucideIcons.arrowRight,
                  size: Measure.iconSm,
                ),
                child: Text(
                  maintenance.totalRecords == 0
                      ? 'Record a service'
                      : 'See the services',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The plan from the newest service.
///
/// Only that one: an older record's plan was superseded by the service that
/// came after it, which is the backend's rule and why this figure is read
/// rather than worked out from the history.
class _NextService extends StatelessWidget {
  const _NextService({required this.maintenance});

  final MaintenanceOverview maintenance;

  @override
  Widget build(BuildContext context) {
    final days = maintenance.daysUntilNextService;
    final overdue = days != null && days < 0;
    final tone = overdue
        ? Tone.critical
        : (days != null && days <= 7 ? Tone.warning : Tone.info);
    final colours = context.toneColors(tone);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colours.tint,
        borderRadius: Corner.control,
        border: Border.all(color: colours.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(Gap.md),
        child: Row(
          children: [
            Icon(
              overdue ? LucideIcons.circleAlert : LucideIcons.wrench,
              size: Measure.iconSm,
              color: colours.onTint,
            ),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: Text(
                // The day count is the server's, against its own today; the
                // app never subtracts dates itself.
                'Next service ${days == null ? '' : '${Fmt.overdueBy(days)} · '}'
                '${Fmt.day(maintenance.nextServiceDate)}',
                style: context.texts.small.copyWith(
                  color: colours.onTint,
                  fontWeight: FontWeight.w500,
                  fontFeatures: AppTheme.numericFeatures,
                ),
                maxLines: 2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Who is driving it, and how long this vehicle has been handed around.
class _DriverCard extends ConsumerWidget {
  const _DriverCard({required this.overview, this.vehicleId});

  final VehicleOverview overview;

  /// Null only for a vehicle with no id, which the server never sends; it is
  /// nullable because the model's id is.
  final int? vehicleId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final driver = overview.driver;
    final assignments = overview.assignments;
    final texts = context.texts;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            title: 'Driver',
            subtitle: assignments.total == 0
                ? 'No spell has ever been recorded.'
                : '${Fmt.count(assignments.total)} '
                      '${assignments.total == 1 ? 'spell' : 'spells'} in this '
                      'vehicle’s history.',
          ),
          const SizedBox(height: Gap.lg),
          if (driver == null)
            _NoDriver(contact: overview.vehicle.driverName)
          else ...[
            Row(
              children: [
                AppAvatar(name: driver.fullName, size: 44),
                const SizedBox(width: Gap.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        driver.fullName,
                        style: texts.p.copyWith(fontWeight: FontWeight.w600),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        driver.phone,
                        style: texts.muted.copyWith(
                          fontFeatures: AppTheme.numericFeatures,
                        ),
                      ),
                    ],
                  ),
                ),
                StatusChip.driver(driver.status, dense: true),
              ],
            ),
            const SizedBox(height: Gap.lg),
            FactGrid(
              facts: [
                Fact('Licence', driver.licenceNumber),
                Fact('Licence expires', Fmt.day(driver.licenceExpiryDate)),
                Fact(
                  'Holding since',
                  Fmt.day(assignments.current?.assignedAt),
                ),
                Fact(
                  'For',
                  assignments.current == null
                      ? null
                      // The server counted these days, as it counts every
                      // other figure on this page.
                      : '${Fmt.count(assignments.current!.days)} '
                            '${assignments.current!.days == 1 ? 'day' : 'days'}',
                ),
              ],
            ),
            if (driver.licenceExpiryStatus case final status?
                when status != DocumentExpiryStatus.valid) ...[
              const SizedBox(height: Gap.md),
              Align(
                alignment: Alignment.centerLeft,
                child: CountdownBadge(
                  status: status,
                  days: driver.daysUntilLicenceExpiry,
                ),
              ),
            ],
          ],
          if (vehicleId case final id?) ...[
            const SizedBox(height: Gap.lg),
            Align(
              alignment: Alignment.centerLeft,
              // The current spell is a summary; who else has had this vehicle
              // is the assignment history, which this narrows to one vehicle
              // rather than drawing a second list here.
              child: ShadButton.ghost(
                onPressed: () {
                  ref.read(assignmentQueryProvider.notifier)
                    ..setVehicle(id)
                    ..setDriver(null)
                    ..setActive(null);
                  goToSection(context, ref, AppSection.assignments);
                },
                trailing: const Icon(
                  LucideIcons.arrowRight,
                  size: Measure.iconSm,
                ),
                child: Text(
                  assignments.total == 0
                      ? 'Hand it over'
                      : 'See who has had it',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _NoDriver extends StatelessWidget {
  const _NoDriver({this.contact});

  /// The vehicle's free-text contact, which the backend keeps for exactly this
  /// case: somebody to ring, with no licence checked and no spell recorded.
  final String? contact;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final hasContact = contact != null && contact!.trim().isNotEmpty;

    return Row(
      children: [
        Icon(LucideIcons.userX, size: Measure.iconMd, color: surfaces.inkFaint),
        const SizedBox(width: Gap.md),
        Expanded(
          child: Text(
            hasContact
                ? 'Nobody is assigned. Recorded contact: $contact.'
                : 'Nobody is assigned to this vehicle.',
            style: context.texts.muted,
          ),
        ),
      ],
    );
  }
}

/// The shape of the page while it loads, rather than a spinner: the cards are
/// where they will be, so nothing jumps when the answer lands.
class _OverviewSkeleton extends StatelessWidget {
  const _OverviewSkeleton();

  @override
  Widget build(BuildContext context) {
    return const LoadingSkeleton(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SkeletonBox(height: 220, radius: Corner.card),
          SizedBox(height: Gap.lg),
          SkeletonBox(height: 150, radius: Corner.card),
          SizedBox(height: Gap.lg),
          SkeletonBox(height: 190, radius: Corner.card),
        ],
      ),
    );
  }
}

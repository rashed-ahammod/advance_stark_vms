import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/app_colors.dart';
import '../config/app_theme.dart';
import '../config/design.dart';
import '../config/formats.dart';
import '../models/dashboard_summary.dart';
import '../models/expiry_status.dart';
import '../models/fleet_alert.dart';
import '../models/page_response.dart';
import '../models/vehicle.dart';
import '../providers/dashboard_providers.dart';
import '../repositories/api_exception.dart';
import '../widgets/alert_row.dart';
import '../widgets/app_card.dart';
import '../widgets/app_page.dart';
import '../widgets/choice_chips.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_skeletons.dart';
import '../widgets/section_header.dart';
import '../widgets/share_meter.dart';
import '../widgets/stat_tile.dart';
import '../widgets/status_chip.dart';

/// What the fleet looks like today, and what needs doing about it.
///
/// Two requests, no more: `/dashboard/summary` for every figure on the page
/// and `/dashboard/alerts` for the feed. The counts are deliberately not
/// derived from lists the app happens to have loaded - a figure counted from a
/// page of twenty rows would be wrong the moment the fleet had twenty-one, and
/// two tiles counting separately could disagree about what "today" is. The
/// server counts everything against one day and sends that day with the
/// answer, which is what the page's "as of" line shows.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(dashboardSummaryProvider);

    return AppPage(
      title: 'Dashboard',
      subtitle: switch (summary) {
        AsyncData(:final value) =>
          'The fleet as counted on ${Fmt.longDay(value.asOf)}',
        AsyncError() => 'The figures could not be loaded',
        _ => 'Counting the fleet',
      },
      actions: [
        ShadButton.outline(
          onPressed: () => ref.refreshDashboard(),
          leading: const Icon(LucideIcons.refreshCw, size: Measure.iconSm),
          child: const Text('Refresh'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          switch (summary) {
            AsyncData(:final value) => _Figures(summary: value),
            AsyncError(:final error) => AppCard(
              child: ErrorView(
                failure: _asApiException(error),
                onRetry: () => ref.refreshDashboard(),
              ),
            ),
            _ => const _FiguresSkeleton(),
          },
          const SizedBox(height: Gap.xl),
          const AlertsCard(),
        ],
      ),
    );
  }
}

/// A failure that came through a provider rather than straight from a
/// repository. Everything the repositories throw is an [ApiException]; this
/// only has to cope with the unlikely rest, and does so without pretending to
/// know what went wrong.
ApiException _asApiException(Object error) => error is ApiException
    ? error
    : ApiException(message: error.toString());

class _Figures extends StatelessWidget {
  const _Figures({required this.summary});

  final DashboardSummary summary;

  @override
  Widget build(BuildContext context) {
    final vehicles = summary.vehicles;
    final drivers = summary.drivers;
    final documents = summary.documents;
    final maintenance = summary.maintenance;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TileGrid(
          children: [
            StatTile(
              label: 'Vehicles',
              value: vehicles.total,
              icon: LucideIcons.car,
              caption: '${Fmt.count(vehicles.active)} in service, '
                  '${Fmt.count(vehicles.inactive)} inactive',
            ),
            StatTile(
              label: 'Drivers',
              value: drivers.total,
              icon: LucideIcons.users,
              caption: '${Fmt.count(drivers.assigned)} hold a vehicle, '
                  '${Fmt.count(drivers.unassigned)} do not',
            ),
            // The two figures that are a state rather than a count, so they
            // are the two that wear a colour - and each says in words what the
            // colour means.
            StatTile(
              label: 'Papers lapsed',
              value: documents.expired,
              icon: LucideIcons.fileText,
              tone: documents.expired > 0 ? Tone.critical : Tone.good,
              toneLabel: documents.expired > 0
                  ? 'Renew these now'
                  : 'Everything in force',
              caption: '${Fmt.count(documents.expiringSoon)} more lapse '
                  '${Fmt.window(documents.warningDays)}',
            ),
            StatTile(
              label: 'Services due',
              value: maintenance.dueInNext30Days,
              icon: LucideIcons.wrench,
              tone: maintenance.dueInNext30Days > 0 ? Tone.warning : Tone.good,
              toneLabel: maintenance.dueInNext30Days > 0
                  ? 'Within 30 days'
                  : 'Nothing booked in',
              caption: maintenance.lastServiceDate == null
                  ? 'No service recorded yet'
                  : 'Last service ${Fmt.day(maintenance.lastServiceDate)}',
            ),
          ],
        ),
        const SizedBox(height: Gap.lg),
        _Pair(
          first: _FleetCard(vehicles: vehicles),
          second: _PapersCard(documents: documents, drivers: drivers),
        ),
        const SizedBox(height: Gap.lg),
        _MaintenanceCard(maintenance: maintenance),
      ],
    );
  }
}

/// Two cards side by side where there is room, stacked where there is not.
class _Pair extends StatelessWidget {
  const _Pair({required this.first, required this.second});

  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) {
    if (Layout.of(context).isCompact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [first, const SizedBox(height: Gap.lg), second],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: first),
        const SizedBox(width: Gap.lg),
        Expanded(child: second),
      ],
    );
  }
}

/// The stat tiles, as many to a row as the layout allows.
class TileGrid extends StatelessWidget {
  const TileGrid({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final columns = Layout.of(context).statColumns;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width =
            (constraints.maxWidth - Gap.lg * (columns - 1)) / columns;
        return Wrap(
          spacing: Gap.lg,
          runSpacing: Gap.lg,
          children: [
            for (final child in children)
              SizedBox(width: width > 0 ? width : constraints.maxWidth, child: child),
          ],
        );
      },
    );
  }
}

/// Where the fleet is: one bar, because these four add up to the whole fleet.
class _FleetCard extends StatelessWidget {
  const _FleetCard({required this.vehicles});

  final VehicleSummary vehicles;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            title: 'Where the fleet is',
            subtitle: vehicles.withoutDriver == 0
                ? 'Every vehicle has a driver'
                : '${Fmt.count(vehicles.withoutDriver)} without a driver',
          ),
          const SizedBox(height: Gap.lg),
          ShareMeter(
            semanticsLabel: 'Vehicles by status',
            shares: [
              Share(
                tone: VehicleStatus.available.tone,
                label: VehicleStatus.available.label,
                value: vehicles.available,
              ),
              Share(
                tone: VehicleStatus.inUse.tone,
                label: VehicleStatus.inUse.label,
                value: vehicles.inUse,
              ),
              Share(
                tone: VehicleStatus.maintenance.tone,
                label: VehicleStatus.maintenance.label,
                value: vehicles.underMaintenance,
              ),
              Share(
                tone: VehicleStatus.inactive.tone,
                label: VehicleStatus.inactive.label,
                value: vehicles.inactive,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Papers and licences, as counted buckets rather than as a bar.
///
/// Not a stacked meter, and the reason is worth recording: these four buckets
/// are valid, expiring, expired and no-date, which in this palette are the
/// green, the amber, the red and the grey - with nothing between the green and
/// the amber, the one neighbouring pair a red-green colourblind reader cannot
/// separate. The vehicle bar has "in use" sitting between them, so it is safe;
/// this one would not be. Counted rows with chips say the same thing and
/// depend on no colour at all.
class _PapersCard extends StatelessWidget {
  const _PapersCard({required this.documents, required this.drivers});

  final DocumentSummary documents;
  final DriverSummary drivers;

  @override
  Widget build(BuildContext context) {
    final licences = drivers.licences;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            title: 'Papers and licences',
            subtitle: 'Expiring counts anything due '
                '${Fmt.window(documents.warningDays)}',
          ),
          const SizedBox(height: Gap.lg),
          _BucketTable(
            rowLabels: const ['Vehicle papers', 'Driving licences'],
            buckets: [
              (
                DocumentExpiryStatus.expired,
                documents.expired,
                licences.expired,
              ),
              (
                DocumentExpiryStatus.expiringSoon,
                documents.expiringSoon,
                licences.expiringSoon,
              ),
              (DocumentExpiryStatus.valid, documents.valid, licences.valid),
              (
                DocumentExpiryStatus.noExpiry,
                documents.noExpiry,
                licences.noExpiry,
              ),
            ],
          ),
          if (documents.archived > 0) ...[
            const SizedBox(height: Gap.md),
            Text(
              // Said plainly because it is a question people ask of a figure
              // that fell: a renewed paper leaves the count rather than
              // staying in it as a lapsed one.
              '${Fmt.count(documents.archived)} replaced papers are archived '
              'and not counted here',
              style: context.texts.muted.copyWith(
                color: context.surfaces.inkFaint,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A small table: one row per bucket, one column per subject.
class _BucketTable extends StatelessWidget {
  const _BucketTable({required this.rowLabels, required this.buckets});

  final List<String> rowLabels;
  final List<(DocumentExpiryStatus, int, int)> buckets;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final surfaces = context.surfaces;

    Widget figure(int value, {required bool emphasise}) => Expanded(
      child: Text(
        Fmt.count(value),
        textAlign: TextAlign.end,
        style: texts.table.copyWith(
          fontWeight: emphasise && value > 0
              ? FontWeight.w700
              : FontWeight.w400,
          color: value == 0 ? surfaces.inkFaint : surfaces.ink,
          fontFeatures: AppTheme.numericFeatures,
        ),
      ),
    );

    return Column(
      children: [
        Row(
          children: [
            const Expanded(flex: 3, child: SizedBox.shrink()),
            for (final label in rowLabels)
              Expanded(
                child: Text(
                  label,
                  textAlign: TextAlign.end,
                  style: texts.muted.copyWith(color: surfaces.inkMuted),
                  maxLines: 2,
                ),
              ),
          ],
        ),
        const SizedBox(height: Gap.sm),
        for (final (status, documents, licences) in buckets)
          Padding(
            padding: const EdgeInsets.only(bottom: Gap.sm),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: StatusChip.expiry(status, dense: true),
                  ),
                ),
                // The lapsed row is the one worth reading first, so its
                // figures are the only ones set in bold.
                figure(
                  documents,
                  emphasise: status == DocumentExpiryStatus.expired,
                ),
                figure(
                  licences,
                  emphasise: status == DocumentExpiryStatus.expired,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _MaintenanceCard extends StatelessWidget {
  const _MaintenanceCard({required this.maintenance});

  final MaintenanceSummary maintenance;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionHeader(
            title: 'Service and spend',
            // No currency symbol anywhere: the backend stores a cost as a
            // plain decimal and names no currency, so neither does the app.
            subtitle: 'Costs as recorded, in whatever currency they were '
                'entered',
          ),
          const SizedBox(height: Gap.lg),
          Wrap(
            spacing: Gap.xl,
            runSpacing: Gap.lg,
            children: [
              _Figure(
                label: 'Services recorded',
                value: Fmt.count(maintenance.totalRecords),
              ),
              _Figure(
                label: 'Total cost',
                value: Fmt.amount(maintenance.totalCost),
              ),
              _Figure(
                label: 'Last 30 days',
                value: Fmt.count(maintenance.recordsLast30Days),
                note: 'cost ${Fmt.amount(maintenance.costLast30Days)}',
              ),
              _Figure(
                label: 'Due in 30 days',
                value: Fmt.count(maintenance.dueInNext30Days),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.label, required this.value, this.note});

  final String label;
  final String value;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: context.texts.muted.copyWith(
            color: surfaces.inkMuted,
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.6,
          ),
        ),
        const SizedBox(height: Gap.xs),
        Text(value, style: AppTheme.figure(color: surfaces.ink, fontSize: 22)),
        if (note != null) ...[
          const SizedBox(height: 2),
          Text(
            note!,
            style: context.texts.muted.copyWith(color: surfaces.inkFaint),
          ),
        ],
      ],
    );
  }
}

class _FiguresSkeleton extends StatelessWidget {
  const _FiguresSkeleton();

  @override
  Widget build(BuildContext context) {
    return const LoadingSkeleton(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TileGrid(
            children: [
              StatTileSkeleton(),
              StatTileSkeleton(),
              StatTileSkeleton(),
              StatTileSkeleton(),
            ],
          ),
          SizedBox(height: Gap.lg),
          _Pair(first: _CardSkeleton(), second: _CardSkeleton()),
        ],
      ),
    );
  }
}

class _CardSkeleton extends StatelessWidget {
  const _CardSkeleton();

  @override
  Widget build(BuildContext context) {
    return const AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SkeletonBox(width: 160, height: 14),
          SizedBox(height: Gap.md),
          SkeletonBox(width: 220, height: 10),
          SizedBox(height: Gap.lg),
          SkeletonBox(height: 10, radius: Corner.pill),
          SizedBox(height: Gap.lg),
          SkeletonBox(width: 260, height: 10),
        ],
      ),
    );
  }
}

/// The feed: lapsed papers, lapsed licences and overdue services in one list,
/// worst first - which is the order the backend already sorted them into.
class AlertsCard extends ConsumerWidget {
  const AlertsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = ref.watch(alertQueryProvider);
    final alerts = ref.watch(fleetAlertsProvider);
    final surfaces = context.surfaces;

    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(Gap.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionHeader(
                  title: 'Needs attention',
                  subtitle: 'Papers, licences and services, worst first',
                  count: alerts.value?.totalElements,
                ),
                const SizedBox(height: Gap.md),
                ChoiceChips<AlertSeverity?>(
                  selected: query.severity,
                  onSelect: (severity) =>
                      ref.read(alertQueryProvider.notifier).setSeverity(severity),
                  options: const [
                    (null, 'Everything'),
                    (AlertSeverity.critical, 'Already lapsed'),
                    (AlertSeverity.warning, 'Coming up'),
                  ],
                ),
              ],
            ),
          ),
          switch (alerts) {
            AsyncData(:final value) when value.content.isEmpty => Padding(
              padding: const EdgeInsets.only(bottom: Gap.lg),
              child: EmptyState(
                icon: LucideIcons.circleCheck,
                title: query.severity == null
                    ? 'Nothing needs attention'
                    : 'Nothing in this list',
                message: query.severity == null
                    ? 'No paper has lapsed, no licence is out of date and no '
                          'service is overdue.'
                    : 'Try "Everything" to see the rest of the feed.',
              ),
            ),
            AsyncData(:final value) => _AlertList(page: value),
            AsyncError(:final error) => Padding(
              padding: const EdgeInsets.only(bottom: Gap.lg),
              child: ErrorView(
                failure: _asApiException(error),
                onRetry: () => ref.invalidate(fleetAlertsProvider),
              ),
            ),
            _ => const _AlertsSkeleton(),
          },
          if (alerts.value case final page?)
            if (page.content.isNotEmpty)
              Padding(
                padding: const EdgeInsets.all(Gap.lg),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        Fmt.of(page.content.length, page.totalElements),
                        style: context.texts.muted.copyWith(
                          color: surfaces.inkMuted,
                        ),
                      ),
                    ),
                    if (page.hasNext)
                      ShadButton.ghost(
                        onPressed:
                            ref.read(alertQueryProvider.notifier).canShowMore
                            ? () => ref
                                  .read(alertQueryProvider.notifier)
                                  .showMore()
                            : null,
                        trailing: const Icon(
                          LucideIcons.chevronRight,
                          size: Measure.iconSm,
                        ),
                        child: const Text('Show more'),
                      ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

class _AlertsSkeleton extends StatelessWidget {
  const _AlertsSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.lg),
      child: LoadingSkeleton(
        child: Column(
          children: [
            _AlertRowSkeleton(),
            _AlertRowSkeleton(),
            _AlertRowSkeleton(),
            _AlertRowSkeleton(),
          ],
        ),
      ),
    );
  }
}

class _AlertRowSkeleton extends StatelessWidget {
  const _AlertRowSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(bottom: Gap.md),
      child: Row(
        children: [
          SkeletonBox(width: 34, height: 34, radius: Corner.chip),
          SizedBox(width: Gap.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBox(width: 180, height: 12),
                SizedBox(height: Gap.sm),
                SkeletonBox(width: 120, height: 10),
              ],
            ),
          ),
          SkeletonBox(width: 76, height: 20, radius: Corner.chip),
        ],
      ),
    );
  }
}

class _AlertList extends StatelessWidget {
  const _AlertList({required this.page});

  final PageResponse<FleetAlert> page;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    return Column(
      children: [
        // A hairline above each row, including the first: that one separates
        // the list from the filters above it.
        for (final alert in page.content)
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: surfaces.border)),
            ),
            child: AlertRow(alert: alert),
          ),
      ],
    );
  }
}

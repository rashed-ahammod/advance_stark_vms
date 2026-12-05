import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/app_theme.dart';
import '../config/design.dart';
import '../config/formats.dart';
import '../models/api_meta.dart';
import '../models/maintenance_record.dart';
import '../providers/export_providers.dart';
import '../providers/maintenance_providers.dart';
import '../providers/meta_providers.dart';
import '../providers/vehicle_providers.dart' show SortDir;
import '../repositories/api_exception.dart';
import '../widgets/app_card.dart';
import '../widgets/app_page.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_view.dart';
import '../widgets/export_button.dart';
import '../widgets/filter_select.dart';
import '../widgets/loading_skeletons.dart';
import '../widgets/maintenance_row.dart';
import '../widgets/search_field.dart';
import 'maintenance_actions_sheet.dart';
import 'maintenance_form_sheet.dart';
import 'vehicle_picker_sheet.dart';

/// The fleet's services, newest first.
///
/// Reading is fleet-wide, which is what answers "what has this workshop
/// handled since March" without opening the vehicles one at a time. Writing is
/// not: a service belongs to the vehicle the work was done to, so recording
/// one starts by choosing the vehicle.
///
/// There is no "overdue" filter here, because the backend has none to offer.
/// Whether a service is due is a fact about a vehicle's newest record, which
/// the dashboard and the vehicle's own page report from the server's own
/// count; a filter invented here would disagree with them.
class MaintenanceScreen extends ConsumerWidget {
  const MaintenanceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(maintenanceListProvider);
    final query = ref.watch(maintenanceQueryProvider);

    final rows = switch (list) {
      AsyncData(:final value) when value.isEmpty => _NoRows(query: query),
      AsyncData(:final value) => _Rows(list: value),
      AsyncError(:final error) => Align(
        alignment: Alignment.topCenter,
        child: AppCard(
          child: ErrorView(
            failure: error is ApiException
                ? error
                : ApiException(message: error.toString()),
            onRetry: () => ref.invalidate(maintenanceListProvider),
          ),
        ),
      ),
      _ => const ListSkeleton(rows: 6),
    };

    return AppPage(
      title: 'Maintenance',
      subtitle: switch (list) {
        AsyncData(:final value) => _countLine(value.total, query),
        AsyncError() => 'The services could not be loaded',
        _ => 'Loading the services',
      },
      scrollable: false,
      actions: [
        const ExportButton(kind: ExportKind.maintenance),
        ShadButton(
          onPressed: () => recordService(context, ref),
          leading: const Icon(LucideIcons.plus, size: Measure.iconSm),
          child: const Text('Record service'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Toolbar(),
          const SizedBox(height: Gap.lg),
          Expanded(child: rows),
        ],
      ),
    );
  }

  static String _countLine(int total, MaintenanceQuery query) {
    final noun = total == 1 ? 'service' : 'services';
    if (!query.isNarrowed) {
      return '${Fmt.count(total)} $noun';
    }
    final filters = query.activeFilters;
    return '${Fmt.count(total)} $noun match '
        '${filters == 1 ? 'this filter' : 'these $filters filters'}';
  }
}

/// Chooses a vehicle, then records a service against it. In that order,
/// because there is no endpoint that takes a service without one.
Future<void> recordService(BuildContext context, WidgetRef ref) async {
  final vehicle = await pickVehicle(
    context,
    title: 'Which vehicle was serviced?',
    description: 'A service belongs to one vehicle.',
  );
  final vehicleId = vehicle?.id;
  if (!context.mounted || vehicle == null || vehicleId == null) {
    return;
  }
  await showMaintenanceForm(
    context,
    vehicleId: vehicleId,
    vehicleNumber: vehicle.vehicleNumber,
  );
}

class _Toolbar extends ConsumerWidget {
  const _Toolbar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = ref.watch(maintenanceQueryProvider);
    final notifier = ref.read(maintenanceQueryProvider.notifier);
    final meta = ref.watch(apiMetaProvider).value;
    final compact = Layout.of(context).isCompact;

    final controls = <Widget>[
      FilterSelect<MaintenanceType>(
        placeholder: 'Any work',
        width: 184,
        selected: query.maintenanceType,
        options: [
          for (final type in MaintenanceType.values) (type, type.label),
        ],
        onChanged: notifier.setMaintenanceType,
      ),
      _RangeField(
        label: 'From',
        value: query.from,
        onChanged: (value) => notifier.setRange(from: value, to: query.to),
      ),
      _RangeField(
        label: 'To',
        value: query.to,
        onChanged: (value) => notifier.setRange(from: query.from, to: value),
      ),
      SortControl(
        fields: _sortFields(meta),
        selected: query.sortBy ?? meta?.lists.maintenance.defaultSortBy,
        ascending: (query.sortDir ?? _defaultDir(meta)) == SortDir.asc,
        onField: (field) =>
            notifier.setSort(field, query.sortDir ?? _defaultDir(meta)),
        onDirection: () => notifier.setSort(
          query.sortBy ?? meta?.lists.maintenance.defaultSortBy ?? 'serviceDate',
          (query.sortDir ?? _defaultDir(meta)).opposite,
        ),
      ),
      if (query.vehicleId != null)
        ShadButton.ghost(
          onPressed: () => notifier.setVehicle(null),
          leading: const Icon(LucideIcons.x, size: Measure.iconSm),
          child: const Text('All vehicles'),
        ),
      if (query.isNarrowed)
        ShadButton.ghost(
          onPressed: notifier.clearFilters,
          leading: const Icon(LucideIcons.filterX, size: Measure.iconSm),
          child: Text(
            'Clear ${query.activeFilters} '
            '${query.activeFilters == 1 ? 'filter' : 'filters'}',
          ),
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: compact ? double.infinity : 420,
          child: SearchField(
            initial: query.search,
            placeholder: 'Search by vehicle, workshop or notes',
            onChanged: notifier.setSearch,
          ),
        ),
        const SizedBox(height: Gap.md),
        Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: controls),
      ],
    );
  }

  /// The backend's field names for services, with how each reads. A field it
  /// reports that this screen has no wording for is still offered under its
  /// own name.
  static List<(String, String)> _sortFields(ApiMeta? meta) {
    const labels = {
      'id': 'Recently added',
      'serviceDate': 'Service date',
      'maintenanceType': 'Kind of work',
      'cost': 'Cost',
      'workshopName': 'Workshop',
      'odometerReading': 'Odometer',
      'nextServiceDate': 'Next service',
      'vehicleNumber': 'Vehicle',
      'createdAt': 'Date recorded',
      'updatedAt': 'Last changed',
    };
    final fields = meta?.lists.maintenance.sortableFields ?? const <String>[];
    return [
      for (final field in fields) (field, labels[field] ?? field),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
  }

  static SortDir _defaultDir(ApiMeta? meta) {
    return meta?.lists.maintenance.defaultSortDir.toLowerCase() == 'asc'
        ? SortDir.asc
        : SortDir.desc;
  }
}

/// One end of the date range. Both ends are sent together, because the backend
/// refuses a `to` before a `from`.
class _RangeField extends StatelessWidget {
  const _RangeField({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;

  @override
  Widget build(BuildContext context) {
    // Wide enough for a whole day written out - "30 Jun 2026" beside the
    // calendar icon - because the picker lays its content out in a plain row
    // that cannot shrink, and a narrower box clips the date it is showing.
    return SizedBox(
      width: 208,
      child: ShadDatePicker(
        selected: value,
        placeholder: Text(label),
        formatDate: Fmt.day,
        allowDeselection: true,
        onChanged: onChanged,
      ),
    );
  }
}

class _Rows extends ConsumerStatefulWidget {
  const _Rows({required this.list});

  final MaintenanceList list;

  @override
  ConsumerState<_Rows> createState() => _RowsState();
}

class _RowsState extends ConsumerState<_Rows> {
  final ScrollController _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) {
      return;
    }
    final remaining =
        _scroll.position.maxScrollExtent - _scroll.position.pixels;
    if (remaining < 480) {
      ref.read(maintenanceListProvider.notifier).loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.list;

    return ListView.separated(
      controller: _scroll,
      padding: const EdgeInsets.only(bottom: Gap.xxl),
      itemCount: list.records.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: Gap.sm),
      itemBuilder: (context, index) {
        if (index == list.records.length) {
          return _Tail(list: list);
        }
        final record = list.records[index];
        return MaintenanceRow(
          record: record,
          onTap: () => showMaintenanceActions(context, record: record),
          onActions: () => showMaintenanceActions(context, record: record),
        );
      },
    );
  }
}

class _Tail extends ConsumerWidget {
  const _Tail({required this.list});

  final MaintenanceList list;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (list.moreFailure case final failure?) {
      return Padding(
        padding: const EdgeInsets.only(top: Gap.lg),
        child: Column(
          children: [
            Text(
              failure.message,
              style: context.texts.muted,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: Gap.sm),
            ShadButton.outline(
              onPressed: () =>
                  ref.read(maintenanceListProvider.notifier).loadMore(),
              child: const Text('Try again'),
            ),
          ],
        ),
      );
    }

    if (list.loadingMore) {
      return const Padding(
        padding: EdgeInsets.only(top: Gap.sm),
        child: ListSkeleton(rows: 2),
      );
    }

    if (list.hasNext) {
      return Padding(
        padding: const EdgeInsets.only(top: Gap.lg),
        child: Center(
          child: ShadButton.outline(
            onPressed: () =>
                ref.read(maintenanceListProvider.notifier).loadMore(),
            child: const Text('Load more'),
          ),
        ),
      );
    }

    return const SizedBox(height: Gap.sm);
  }
}

class _NoRows extends ConsumerWidget {
  const _NoRows({required this.query});

  final MaintenanceQuery query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (query.isNarrowed) {
      return EmptyState(
        title: 'No service matches',
        message:
            'Nothing in the history fits the filters and search as they are '
            'set. A narrow date range is the usual reason.',
        icon: LucideIcons.searchX,
        action: ShadButton.outline(
          onPressed: ref.read(maintenanceQueryProvider.notifier).clearFilters,
          child: const Text('Clear filters'),
        ),
      );
    }

    return EmptyState(
      title: 'No services yet',
      message:
          'Record a service and the fleet starts keeping its own history: '
          'what was done, what it cost, and when the next one is due.',
      icon: LucideIcons.wrench,
      action: ShadButton(
        onPressed: () => recordService(context, ref),
        leading: const Icon(LucideIcons.plus, size: Measure.iconSm),
        child: const Text('Record service'),
      ),
    );
  }
}

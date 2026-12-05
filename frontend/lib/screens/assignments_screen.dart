import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/app_theme.dart';
import '../config/design.dart';
import '../config/formats.dart';
import '../models/api_meta.dart';
import '../providers/assignment_providers.dart';
import '../providers/export_providers.dart';
import '../providers/meta_providers.dart';
import '../providers/vehicle_providers.dart' show SortDir;
import '../repositories/api_exception.dart';
import '../widgets/app_card.dart';
import '../widgets/app_page.dart';
import '../widgets/assignment_row.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_view.dart';
import '../widgets/export_button.dart';
import '../widgets/filter_select.dart';
import '../widgets/loading_skeletons.dart';
import '../widgets/notify.dart';
import '../widgets/search_field.dart';
import 'assignment_sheet.dart';
import 'driver_picker_sheet.dart';
import 'vehicle_picker_sheet.dart';

/// Who held which vehicle, and when.
///
/// The history is read-only at the backend: no endpoint creates, edits or
/// deletes a spell, so nothing here pretends to. The rows are written as a
/// consequence of handing a vehicle over and taking it back, which is why the
/// one thing this page offers besides reading is that handover - and it goes
/// through the vehicle, because that is where the backend put it.
class AssignmentsScreen extends ConsumerWidget {
  const AssignmentsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(assignmentListProvider);
    final query = ref.watch(assignmentQueryProvider);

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
            onRetry: () => ref.invalidate(assignmentListProvider),
          ),
        ),
      ),
      _ => const ListSkeleton(rows: 6),
    };

    return AppPage(
      title: 'Assignments',
      subtitle: switch (list) {
        AsyncData(:final value) => _countLine(value.total, query),
        AsyncError() => 'The history could not be loaded',
        _ => 'Loading the history',
      },
      scrollable: false,
      actions: [
        const ExportButton(kind: ExportKind.assignments),
        ShadButton(
          onPressed: () => handOver(context, ref),
          leading: const Icon(LucideIcons.plus, size: Measure.iconSm),
          child: const Text('Hand over a vehicle'),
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

  static String _countLine(int total, AssignmentQuery query) {
    final noun = total == 1 ? 'spell' : 'spells';
    if (!query.isNarrowed) {
      return '${Fmt.count(total)} $noun';
    }
    final filters = query.activeFilters;
    return '${Fmt.count(total)} $noun match '
        '${filters == 1 ? 'this filter' : 'these $filters filters'}';
  }
}

/// Hands a vehicle to a driver: the vehicle first, then who takes it.
///
/// In that order because the backend's endpoint is the vehicle's, and because
/// which drivers may be offered depends on nothing about the vehicle - the
/// picker asks for active drivers holding nothing, which is what the server
/// will accept whichever vehicle it is.
Future<void> handOver(BuildContext context, WidgetRef ref) async {
  final vehicle = await pickVehicle(
    context,
    title: 'Which vehicle is being handed over?',
    description: 'A spell opens on one vehicle.',
  );
  final vehicleId = vehicle?.id;
  if (!context.mounted || vehicle == null || vehicleId == null) {
    return;
  }

  final driver = await pickDriver(
    context,
    vehicleNumber: vehicle.vehicleNumber,
  );
  final driverId = driver?.id;
  if (!context.mounted || driver == null || driverId == null) {
    return;
  }

  try {
    await ref
        .read(assignmentListProvider.notifier)
        .assign(vehicleId, driverId);
    if (!context.mounted) {
      return;
    }
    showDone(
      context,
      '${vehicle.vehicleNumber} was handed to ${driver.fullName}',
    );
  } on ApiException catch (failure) {
    if (!context.mounted) {
      return;
    }
    showFailure(
      context,
      failure,
      whileDoing: 'hand ${vehicle.vehicleNumber} to ${driver.fullName}',
    );
  }
}

class _Toolbar extends ConsumerWidget {
  const _Toolbar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = ref.watch(assignmentQueryProvider);
    final notifier = ref.read(assignmentQueryProvider.notifier);
    final meta = ref.watch(apiMetaProvider).value;
    final compact = Layout.of(context).isCompact;

    final controls = <Widget>[
      // Three-valued, like the parameter: no choice is the whole history.
      FilterSelect<bool>(
        placeholder: 'Any spell',
        width: 176,
        selected: query.active,
        options: const [(true, 'Driving now'), (false, 'Handed back')],
        onChanged: notifier.setActive,
      ),
      _RangeField(
        label: 'Taken from',
        value: query.from,
        onChanged: notifier.setFrom,
      ),
      _RangeField(
        label: 'Taken until',
        value: query.to,
        onChanged: notifier.setTo,
      ),
      SortControl(
        fields: _sortFields(meta),
        selected: query.sortBy ?? meta?.lists.assignments.defaultSortBy,
        ascending: (query.sortDir ?? _defaultDir(meta)) == SortDir.asc,
        onField: (field) =>
            notifier.setSort(field, query.sortDir ?? _defaultDir(meta)),
        onDirection: () => notifier.setSort(
          query.sortBy ??
              meta?.lists.assignments.defaultSortBy ??
              'assignedAt',
          (query.sortDir ?? _defaultDir(meta)).opposite,
        ),
      ),
      if (query.vehicleId != null)
        ShadButton.ghost(
          onPressed: () => notifier.setVehicle(null),
          leading: const Icon(LucideIcons.x, size: Measure.iconSm),
          child: const Text('All vehicles'),
        ),
      if (query.driverId != null)
        ShadButton.ghost(
          onPressed: () => notifier.setDriver(null),
          leading: const Icon(LucideIcons.x, size: Measure.iconSm),
          child: const Text('All drivers'),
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
            // The recorded name, which is what the server matches on: a spell
            // is found as the history describes it, even after a rename.
            placeholder: 'Search by vehicle or driver name',
            onChanged: notifier.setSearch,
          ),
        ),
        const SizedBox(height: Gap.md),
        Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: controls),
      ],
    );
  }

  /// The backend's field names for spells, with how each reads. A field it
  /// reports that this screen has no wording for is still offered under its
  /// own name.
  static List<(String, String)> _sortFields(ApiMeta? meta) {
    const labels = {
      'id': 'Recently recorded',
      'assignedAt': 'Taken',
      'releasedAt': 'Handed back',
      'driverName': 'Driver',
      'vehicleNumber': 'Vehicle',
    };
    final fields = meta?.lists.assignments.sortableFields ?? const <String>[];
    return [
      for (final field in fields) (field, labels[field] ?? field),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
  }

  static SortDir _defaultDir(ApiMeta? meta) {
    return meta?.lists.assignments.defaultSortDir.toLowerCase() == 'asc'
        ? SortDir.asc
        : SortDir.desc;
  }
}

/// One end of the range on the day a spell began.
///
/// The two ends are set independently, unlike the maintenance screen's: the
/// assignment endpoint places no condition on them, so there is no refused
/// pair to keep off the wire.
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
    // Wide enough for a whole day written out beside the calendar icon,
    // because the picker lays its content out in a row that cannot shrink.
    return SizedBox(
      width: 216,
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

  final AssignmentList list;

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
      ref.read(assignmentListProvider.notifier).loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.list;
    final query = ref.watch(assignmentQueryProvider);

    return ListView.separated(
      controller: _scroll,
      padding: const EdgeInsets.only(bottom: Gap.xxl),
      itemCount: list.spells.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: Gap.sm),
      itemBuilder: (context, index) {
        if (index == list.spells.length) {
          return _Tail(list: list);
        }
        final spell = list.spells[index];
        return AssignmentRow(
          spell: spell,
          // Narrowed to one vehicle or one driver, the heading already says
          // which; repeating it on every row says nothing.
          showVehicle: query.vehicleId == null,
          showDriver: query.driverId == null,
          onTap: () => showAssignment(context, spell: spell),
        );
      },
    );
  }
}

class _Tail extends ConsumerWidget {
  const _Tail({required this.list});

  final AssignmentList list;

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
                  ref.read(assignmentListProvider.notifier).loadMore(),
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
                ref.read(assignmentListProvider.notifier).loadMore(),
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

  final AssignmentQuery query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (query.isNarrowed) {
      return EmptyState(
        title: 'No spell matches',
        message:
            'Nothing in the history fits the filters and search as they are '
            'set. A range that reads backwards matches nothing at all, which '
            'is the usual reason.',
        icon: LucideIcons.searchX,
        action: ShadButton.outline(
          onPressed: ref.read(assignmentQueryProvider.notifier).clearFilters,
          child: const Text('Clear filters'),
        ),
      );
    }

    return EmptyState(
      title: 'No vehicle has been handed over yet',
      message:
          'Hand a vehicle to a driver and the spell is recorded here: who '
          'took it, when, and for how long they kept it.',
      icon: LucideIcons.clipboardList,
      action: ShadButton(
        onPressed: () => handOver(context, ref),
        leading: const Icon(LucideIcons.plus, size: Measure.iconSm),
        child: const Text('Hand over a vehicle'),
      ),
    );
  }
}

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/app_theme.dart';
import '../config/design.dart';
import '../config/formats.dart';
import '../models/api_meta.dart';
import '../models/driver.dart';
import '../models/expiry_status.dart';
import '../providers/driver_providers.dart';
import '../providers/export_providers.dart';
import '../providers/meta_providers.dart';
import '../providers/vehicle_providers.dart' show SortDir;
import '../repositories/api_exception.dart';
import '../widgets/app_card.dart';
import '../widgets/app_page.dart';
import '../widgets/driver_row.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_view.dart';
import '../widgets/export_button.dart';
import '../widgets/filter_select.dart';
import '../widgets/loading_skeletons.dart';
import '../widgets/search_field.dart';
import 'driver_actions_sheet.dart';
import 'driver_detail_screen.dart';
import 'driver_form_sheet.dart';

/// The drivers, as a list that is always the server's answer.
///
/// Built like the vehicle list, and for the same reasons: every control is a
/// query parameter, the count above the rows is the server's `totalElements`
/// for that query, and the order is the backend's own default until the reader
/// chooses one.
///
/// The one filter that is not on the vehicle list is the licence's expiry
/// state. It is there because the backend classifies a licence exactly as it
/// classifies a vehicle's papers, and because "who cannot be given a vehicle
/// today" is the question this screen is most often opened to answer.
class DriversScreen extends ConsumerWidget {
  const DriversScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(driverListProvider);
    final query = ref.watch(driverQueryProvider);
    final layout = Layout.of(context);
    final selected = layout.hasRoomForDetail
        ? ref.watch(selectedDriverProvider)
        : null;

    final rows = switch (list) {
      AsyncData(:final value) when value.isEmpty => _NoRows(
        narrowed: query.isNarrowed,
        onClear: () => ref.read(driverQueryProvider.notifier).clearFilters(),
      ),
      AsyncData(:final value) => _Rows(list: value, selectedId: selected),
      AsyncError(:final error) => Align(
        alignment: Alignment.topCenter,
        child: AppCard(
          child: ErrorView(
            failure: _asApiException(error),
            onRetry: () => ref.invalidate(driverListProvider),
          ),
        ),
      ),
      _ => const ListSkeleton(rows: 6),
    };

    return AppPage(
      title: 'Drivers',
      subtitle: switch (list) {
        AsyncData(:final value) => _countLine(value.total, query),
        AsyncError() => 'The drivers could not be loaded',
        _ => 'Loading the drivers',
      },
      scrollable: false,
      actions: [
        const ExportButton(kind: ExportKind.drivers),
        ShadButton(
          onPressed: () => showDriverForm(context),
          leading: const Icon(LucideIcons.plus, size: Measure.iconSm),
          child: const Text('Add driver'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Toolbar(),
          const SizedBox(height: Gap.lg),
          Expanded(
            child: selected == null
                ? rows
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 3, child: rows),
                      const SizedBox(width: Gap.lg),
                      Expanded(
                        flex: 4,
                        child: DriverPane(
                          driverId: selected,
                          onClose: () => ref
                              .read(selectedDriverProvider.notifier)
                              .close(),
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  static String _countLine(int total, DriverQuery query) {
    final noun = total == 1 ? 'driver' : 'drivers';
    if (!query.isNarrowed) {
      return '${Fmt.count(total)} $noun';
    }
    final filters = query.activeFilters;
    return '${Fmt.count(total)} $noun match '
        '${filters == 1 ? 'this filter' : 'these $filters filters'}';
  }
}

ApiException _asApiException(Object error) => error is ApiException
    ? error
    : ApiException(message: error.toString());

class _Toolbar extends ConsumerWidget {
  const _Toolbar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = ref.watch(driverQueryProvider);
    final notifier = ref.read(driverQueryProvider.notifier);
    final meta = ref.watch(apiMetaProvider).value;
    final compact = Layout.of(context).isCompact;

    final filters = <Widget>[
      FilterSelect<DriverStatus>(
        placeholder: 'Any status',
        selected: query.status,
        options: [
          for (final status in DriverStatus.values) (status, status.label),
        ],
        onChanged: notifier.setStatus,
      ),
      FilterSelect<DocumentExpiryStatus>(
        placeholder: 'Any licence',
        width: 184,
        selected: query.licenceExpiryStatus,
        options: [
          for (final status in DocumentExpiryStatus.values)
            (status, 'Licence ${status.label.toLowerCase()}'),
        ],
        onChanged: notifier.setLicenceExpiryStatus,
      ),
      FilterSelect<bool>(
        placeholder: 'Vehicle: any',
        width: 176,
        selected: query.assigned,
        options: const [(true, 'Holds a vehicle'), (false, 'Holds none')],
        onChanged: notifier.setAssigned,
      ),
      SortControl(
        fields: _sortFields(meta),
        selected: query.sortBy ?? meta?.lists.drivers.defaultSortBy,
        ascending: (query.sortDir ?? _defaultDir(meta)) == SortDir.asc,
        onField: (field) =>
            notifier.setSort(field, query.sortDir ?? _defaultDir(meta)),
        onDirection: () => notifier.setSort(
          query.sortBy ?? meta?.lists.drivers.defaultSortBy ?? 'id',
          (query.sortDir ?? _defaultDir(meta)).opposite,
        ),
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
            placeholder: 'Search by name, phone, licence or ID',
            onChanged: notifier.setSearch,
          ),
        ),
        const SizedBox(height: Gap.md),
        Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: filters),
      ],
    );
  }

  /// The backend's field names for drivers, with how each reads. A field it
  /// reports that this screen has no wording for is still offered under its
  /// own name.
  static List<(String, String)> _sortFields(ApiMeta? meta) {
    const labels = {
      'id': 'Recently added',
      'fullName': 'Name',
      'phone': 'Phone',
      'licenceNumber': 'Licence number',
      'licenceExpiryDate': 'Licence expiry',
      'nationalId': 'National ID',
      'dateOfBirth': 'Date of birth',
      'email': 'Email',
      'joiningDate': 'Joining date',
      'status': 'Status',
      'createdAt': 'Date added',
      'updatedAt': 'Last changed',
    };
    final fields = meta?.lists.drivers.sortableFields ?? const <String>[];
    return [
      for (final field in fields) (field, labels[field] ?? field),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
  }

  static SortDir _defaultDir(ApiMeta? meta) {
    return meta?.lists.drivers.defaultSortDir.toLowerCase() == 'asc'
        ? SortDir.asc
        : SortDir.desc;
  }
}

class _Rows extends ConsumerStatefulWidget {
  const _Rows({required this.list, this.selectedId});

  final DriverList list;
  final int? selectedId;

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
      ref.read(driverListProvider.notifier).loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.list;

    return ListView.separated(
      controller: _scroll,
      padding: const EdgeInsets.only(bottom: Gap.xxl),
      itemCount: list.drivers.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: Gap.sm),
      itemBuilder: (context, index) {
        if (index == list.drivers.length) {
          return _Tail(list: list);
        }
        final driver = list.drivers[index];
        return DriverRow(
          driver: driver,
          selected: driver.id == widget.selectedId,
          onTap: () => openDriver(context, ref, driver.id!),
          onActions: () => showDriverActions(context, driver: driver),
        );
      },
    );
  }
}

class _Tail extends ConsumerWidget {
  const _Tail({required this.list});

  final DriverList list;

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
                  ref.read(driverListProvider.notifier).loadMore(),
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
            onPressed: () => ref.read(driverListProvider.notifier).loadMore(),
            child: const Text('Load more'),
          ),
        ),
      );
    }

    if (list.drivers.length < list.total) {
      return Padding(
        padding: const EdgeInsets.only(top: Gap.lg),
        child: Center(
          child: Text(
            'That is everything the server sent. Refresh for the latest count.',
            style: context.texts.muted,
          ),
        ),
      );
    }

    return const SizedBox(height: Gap.sm);
  }
}

class _NoRows extends StatelessWidget {
  const _NoRows({required this.narrowed, required this.onClear});

  final bool narrowed;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    if (narrowed) {
      return EmptyState(
        title: 'No driver matches',
        message:
            'Nobody on the list fits the filters and search as they are set. '
            'Clearing them brings everyone back.',
        icon: LucideIcons.searchX,
        action: ShadButton.outline(
          onPressed: onClear,
          child: const Text('Clear filters'),
        ),
      );
    }

    return EmptyState(
      title: 'No drivers yet',
      message:
          'Add a driver and they can be given a vehicle, and their licence '
          'watched for expiry.',
      icon: LucideIcons.users,
      action: ShadButton(
        onPressed: () => showDriverForm(context),
        leading: const Icon(LucideIcons.plus, size: Measure.iconSm),
        child: const Text('Add driver'),
      ),
    );
  }
}

/// Opens one driver: in the pane beside the list where there is room, and as a
/// page of its own where there is not.
void openDriver(BuildContext context, WidgetRef ref, int id) {
  if (Layout.of(context).hasRoomForDetail) {
    ref.read(selectedDriverProvider.notifier).open(id);
    return;
  }
  Navigator.of(context).push(driverRoute(id));
}

Route<void> driverRoute(int id) {
  return PageRouteBuilder<void>(
    transitionDuration: Motion.base,
    reverseTransitionDuration: Motion.fast,
    pageBuilder: (context, animation, _) => _DriverPage(driverId: id),
    transitionsBuilder: (context, animation, _, child) {
      return FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Motion.enter),
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.04, 0),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: animation, curve: Motion.enter)),
          child: child,
        ),
      );
    },
  );
}

class _DriverPage extends StatelessWidget {
  const _DriverPage({required this.driverId});

  final int driverId;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: context.surfaces.page,
      child: SafeArea(
        child: DriverDetailScreen(
          driverId: driverId,
          onClose: () => Navigator.of(context).maybePop(),
          onDeleted: () => Navigator.of(context).maybePop(),
        ),
      ),
    );
  }
}

/// One driver beside the list, in a viewport of their own; see the vehicle
/// list's pane for why the [MediaQuery] is overridden.
class DriverPane extends StatelessWidget {
  const DriverPane({
    required this.driverId,
    required this.onClose,
    super.key,
  });

  final int driverId;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: surfaces.card,
        borderRadius: Corner.card,
        border: Border.all(color: surfaces.border),
      ),
      child: ClipRRect(
        borderRadius: Corner.card,
        child: LayoutBuilder(
          builder: (context, constraints) {
            return MediaQuery(
              data: MediaQuery.of(context).copyWith(
                size: Size(constraints.maxWidth, constraints.maxHeight),
              ),
              child: DriverDetailScreen(
                key: ValueKey(driverId),
                driverId: driverId,
                onClose: onClose,
                onDeleted: onClose,
              ),
            );
          },
        ),
      ),
    );
  }
}

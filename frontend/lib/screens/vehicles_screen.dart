import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/app_theme.dart';
import '../config/design.dart';
import '../config/formats.dart';
import '../models/api_meta.dart';
import '../models/vehicle.dart';
import '../providers/export_providers.dart';
import '../providers/meta_providers.dart';
import '../providers/vehicle_overview_providers.dart';
import '../providers/vehicle_providers.dart';
import '../repositories/api_exception.dart';
import '../widgets/app_card.dart';
import '../widgets/app_page.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_view.dart';
import '../widgets/export_button.dart';
import '../widgets/filter_select.dart';
import '../widgets/loading_skeletons.dart';
import '../widgets/search_field.dart';
import '../widgets/vehicle_row.dart';
import 'vehicle_actions_sheet.dart';
import 'vehicle_form_sheet.dart';
import 'vehicle_overview_screen.dart';

/// The fleet, as a list that is always the server's answer.
///
/// Every control here is a query parameter. Nothing is filtered or sorted in
/// the app, because the list is one page of a larger set: a status filter
/// applied to twenty loaded rows would hide the matches on page two, and the
/// count above the list - which is the server's `totalElements` for this very
/// query - would then disagree with what is on screen.
class VehiclesScreen extends ConsumerWidget {
  const VehiclesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(vehicleListProvider);
    final query = ref.watch(vehicleQueryProvider);
    final layout = Layout.of(context);
    // A detail pane only where there is room for the list and a readable
    // vehicle beside it. Narrower than that, opening a vehicle is a page of
    // its own, with the back control the reader already expects.
    final selected = layout.hasRoomForDetail
        ? ref.watch(selectedVehicleProvider)
        : null;

    final rows = switch (list) {
      AsyncData(:final value) when value.isEmpty => _NoRows(
        narrowed: query.isNarrowed,
        onClear: () => ref.read(vehicleQueryProvider.notifier).clearFilters(),
      ),
      AsyncData(:final value) => _Rows(list: value, selectedId: selected),
      AsyncError(:final error) => Align(
        alignment: Alignment.topCenter,
        child: AppCard(
          child: ErrorView(
            failure: _asApiException(error),
            onRetry: () => ref.invalidate(vehicleListProvider),
          ),
        ),
      ),
      _ => const ListSkeleton(rows: 6),
    };

    return AppPage(
      title: 'Vehicles',
      subtitle: switch (list) {
        AsyncData(:final value) => _countLine(value.total, query),
        AsyncError() => 'The fleet could not be loaded',
        _ => 'Loading the fleet',
      },
      scrollable: false,
      actions: [
        const ExportButton(kind: ExportKind.vehicles),
        ShadButton(
          onPressed: () => showVehicleForm(context),
          leading: const Icon(LucideIcons.plus, size: Measure.iconSm),
          child: const Text('Add vehicle'),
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
                        child: DetailPane(
                          vehicleId: selected,
                          onClose: () => ref
                              .read(selectedVehicleProvider.notifier)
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

  /// `24 vehicles` plainly, or `24 of 180 vehicles` once the list is narrowed,
  /// so a short list never looks like a small fleet.
  static String _countLine(int total, VehicleQuery query) {
    final noun = total == 1 ? 'vehicle' : 'vehicles';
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

/// Search, filters and sort.
///
/// The sort fields come from `GET /api/meta`, which reports the backend's own
/// `SORTABLE_FIELDS`. While that request is in flight the control is disabled
/// rather than offering a guessed list: an unknown `sortBy` is a `400`, not a
/// parameter the server quietly ignores.
class _Toolbar extends ConsumerWidget {
  const _Toolbar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = ref.watch(vehicleQueryProvider);
    final notifier = ref.read(vehicleQueryProvider.notifier);
    final meta = ref.watch(apiMetaProvider).value;
    final compact = Layout.of(context).isCompact;

    final filters = <Widget>[
      FilterSelect<VehicleStatus>(
        placeholder: 'Any status',
        selected: query.status,
        options: [
          for (final status in VehicleStatus.values) (status, status.label),
        ],
        onChanged: notifier.setStatus,
      ),
      FilterSelect<VehicleType>(
        placeholder: 'Any type',
        selected: query.vehicleType,
        options: [for (final type in VehicleType.values) (type, type.label)],
        onChanged: notifier.setVehicleType,
      ),
      FilterSelect<FuelType>(
        placeholder: 'Any fuel',
        selected: query.fuelType,
        options: [for (final fuel in FuelType.values) (fuel, fuel.label)],
        onChanged: notifier.setFuelType,
      ),
      FilterSelect<bool>(
        placeholder: 'Driver: any',
        width: 172,
        selected: query.assigned,
        options: const [(true, 'Has a driver'), (false, 'Nobody assigned')],
        onChanged: notifier.setAssigned,
      ),
      SortControl(
        fields: _sortFields(meta),
        selected: query.sortBy ?? meta?.lists.vehicles.defaultSortBy,
        ascending: (query.sortDir ?? _defaultDir(meta)) == SortDir.asc,
        onField: (field) => notifier.setSort(
          field,
          query.sortDir ?? _defaultDir(meta),
        ),
        onDirection: () => notifier.setSort(
          query.sortBy ?? meta?.lists.vehicles.defaultSortBy ?? 'id',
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
            placeholder: 'Search by number, brand, model or driver',
            onChanged: notifier.setSearch,
          ),
        ),
        const SizedBox(height: Gap.md),
        // Wrapped rather than scrolled sideways: a filter the reader cannot
        // see is a filter they will not know is on.
        Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: filters),
      ],
    );
  }

  /// The backend's field names, with how each reads. A field it reports that
  /// this list has no wording for is still offered, under its own name, rather
  /// than dropped - the server is the authority on what can be sorted.
  static List<(String, String)> _sortFields(ApiMeta? meta) {
    const labels = {
      'id': 'Recently added',
      'vehicleNumber': 'Vehicle number',
      'vehicleType': 'Type',
      'brand': 'Brand',
      'model': 'Model',
      'manufacturingYear': 'Year',
      'fuelType': 'Fuel',
      'seatingCapacity': 'Seats',
      'currentOdometer': 'Odometer',
      'driverName': 'Driver',
      'status': 'Status',
      'createdAt': 'Date added',
      'updatedAt': 'Last changed',
    };
    final fields = meta?.lists.vehicles.sortableFields ?? const <String>[];
    return [
      for (final field in fields) (field, labels[field] ?? field),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
  }

  static SortDir _defaultDir(ApiMeta? meta) {
    return meta?.lists.vehicles.defaultSortDir.toLowerCase() == 'asc'
        ? SortDir.asc
        : SortDir.desc;
  }
}

/// The rows, with the next page fetched as the end comes into view.
class _Rows extends ConsumerStatefulWidget {
  const _Rows({required this.list, this.selectedId});

  final VehicleList list;

  /// Which row the detail pane is showing, so the list says where the reader
  /// is. Null when there is no pane.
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

  /// Asks for the next page a little before the end, so the list grows
  /// without the reader meeting a spinner. The notifier ignores a second ask
  /// while one is in flight, which is what makes this safe to call on
  /// every scroll frame.
  void _onScroll() {
    if (!_scroll.hasClients) {
      return;
    }
    final remaining = _scroll.position.maxScrollExtent - _scroll.position.pixels;
    if (remaining < 480) {
      ref.read(vehicleListProvider.notifier).loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.list;

    return ListView.separated(
      controller: _scroll,
      padding: const EdgeInsets.only(bottom: Gap.xxl),
      itemCount: list.vehicles.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: Gap.sm),
      itemBuilder: (context, index) {
        if (index == list.vehicles.length) {
          return _Tail(list: list);
        }
        final vehicle = list.vehicles[index];
        return VehicleRow(
          vehicle: vehicle,
          selected: vehicle.id == widget.selectedId,
          onTap: () => openVehicle(context, ref, vehicle.id!),
          onActions: () => showVehicleActions(context, vehicle: vehicle),
        );
      },
    );
  }
}

/// What sits under the last row: more coming, nothing more, or why the next
/// page did not arrive.
class _Tail extends ConsumerWidget {
  const _Tail({required this.list});

  final VehicleList list;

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
              onPressed: () => ref.read(vehicleListProvider.notifier).loadMore(),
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
      // Reachable without scrolling - a keyboard reader, or a short window
      // where the scroll listener never fires.
      return Padding(
        padding: const EdgeInsets.only(top: Gap.lg),
        child: Center(
          child: ShadButton.outline(
            onPressed: () => ref.read(vehicleListProvider.notifier).loadMore(),
            child: const Text('Load more'),
          ),
        ),
      );
    }

    if (list.vehicles.length < list.total) {
      // Only possible if rows were added or removed on the server while this
      // list was being paged; saying so is better than a count that looks wrong.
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

/// An empty list means one of two quite different things, and they need
/// different wording: a fleet with nothing in it yet, or a filter that matches
/// nothing.
class _NoRows extends StatelessWidget {
  const _NoRows({required this.narrowed, required this.onClear});

  final bool narrowed;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    if (narrowed) {
      return EmptyState(
        title: 'No vehicle matches',
        message:
            'Nothing in the fleet fits the filters and search as they are set. '
            'Clearing them brings the whole fleet back.',
        icon: LucideIcons.searchX,
        action: ShadButton.outline(
          onPressed: onClear,
          child: const Text('Clear filters'),
        ),
      );
    }

    return EmptyState(
      title: 'No vehicles yet',
      message:
          'Add the first vehicle and its papers, services and driver can be '
          'recorded against it.',
      icon: LucideIcons.car,
      action: ShadButton(
        onPressed: () => showVehicleForm(context),
        leading: const Icon(LucideIcons.plus, size: Measure.iconSm),
        child: const Text('Add vehicle'),
      ),
    );
  }
}

/// Opens one vehicle: in the pane beside the list where there is room, and as
/// a page of its own where there is not.
void openVehicle(BuildContext context, WidgetRef ref, int id) {
  if (Layout.of(context).hasRoomForDetail) {
    ref.read(selectedVehicleProvider.notifier).open(id);
    return;
  }
  Navigator.of(context).push(vehicleRoute(id));
}

/// The pushed page. Its own route rather than a section of the shell: it is
/// one of many vehicles, and the back control is what a reader reaches for.
Route<void> vehicleRoute(int id) {
  return PageRouteBuilder<void>(
    transitionDuration: Motion.base,
    reverseTransitionDuration: Motion.fast,
    pageBuilder: (context, animation, _) => _VehiclePage(vehicleId: id),
    transitionsBuilder: (context, animation, _, child) {
      // Along the reading direction, far enough to be seen and not so far
      // that it reads as a different place.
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

class _VehiclePage extends StatelessWidget {
  const _VehiclePage({required this.vehicleId});

  final int vehicleId;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: context.surfaces.page,
      child: SafeArea(
        child: VehicleOverviewScreen(
          vehicleId: vehicleId,
          onClose: () => Navigator.of(context).maybePop(),
          onDeleted: () => Navigator.of(context).maybePop(),
        ),
      ),
    );
  }
}

/// One vehicle beside the list.
///
/// The pane is given its own [MediaQuery] size, because it genuinely is a
/// narrower viewport than the window: without that, the overview inside it
/// would read the window's width, lay itself out in two columns and pad
/// itself as though it had the whole page.
class DetailPane extends StatelessWidget {
  const DetailPane({
    required this.vehicleId,
    required this.onClose,
    super.key,
  });

  final int vehicleId;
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
              child: VehicleOverviewScreen(
                key: ValueKey(vehicleId),
                vehicleId: vehicleId,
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

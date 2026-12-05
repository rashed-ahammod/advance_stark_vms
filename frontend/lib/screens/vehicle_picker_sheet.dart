import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/api_config.dart';
import '../config/app_theme.dart';
import '../config/design.dart';
import '../models/page_response.dart';
import '../models/vehicle.dart';
import '../providers/api_providers.dart';
import '../repositories/api_exception.dart';
import '../widgets/app_card.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_skeletons.dart';
import '../widgets/search_field.dart';
import '../widgets/status_chip.dart';
import '../widgets/vehicle_row.dart';

/// Which vehicle a paper belongs to, or whose papers to show.
///
/// Every vehicle is offered, in no particular state: a paper can be filed for
/// a vehicle that is inactive or in maintenance, and the backend places no
/// condition on it. That is why this picker, unlike the driver one, narrows
/// nothing - adding a filter here would be the client inventing a rule.
final _pickerSearch = NotifierProvider.autoDispose<_SearchNotifier, String?>(
  _SearchNotifier.new,
);

class _SearchNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String? value) => state = value;
}

final _vehiclesProvider = FutureProvider.autoDispose<PageResponse<Vehicle>>((
  ref,
) {
  final search = ref.watch(_pickerSearch);
  return ref.watch(vehicleRepositoryProvider).getVehicles(
    search: search,
    sortBy: 'vehicleNumber',
    sortDir: 'asc',
    size: ApiConfig.defaultPageSize,
  );
});

/// Opens the picker and answers with the chosen vehicle, or null if the sheet
/// was dismissed.
Future<Vehicle?> pickVehicle(
  BuildContext context, {
  required String title,
  String? description,
}) {
  return showShadSheet<Vehicle>(
    context: context,
    side: Layout.of(context).isCompact
        ? ShadSheetSide.bottom
        : ShadSheetSide.right,
    builder: (sheetContext) =>
        _VehiclePicker(title: title, description: description),
  );
}

class _VehiclePicker extends ConsumerWidget {
  const _VehiclePicker({required this.title, this.description});

  final String title;
  final String? description;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vehicles = ref.watch(_vehiclesProvider);
    final compact = Layout.of(context).isCompact;

    return ShadSheet(
      title: Text(title),
      description: Text(
        description ?? 'Every vehicle in the fleet, whatever its state.',
      ),
      constraints: compact ? null : const BoxConstraints(maxWidth: 520),
      child: SizedBox(
        height: compact ? 420 : double.maxFinite,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SearchField(
              placeholder: 'Search by number, brand or model',
              onChanged: (text) => ref.read(_pickerSearch.notifier).set(text),
            ),
            const SizedBox(height: Gap.md),
            Expanded(
              child: switch (vehicles) {
                AsyncData(:final value) when value.isEmpty => const EmptyState(
                  title: 'No vehicle matches',
                  message:
                      'Nothing in the fleet fits this search. An empty search '
                      'box shows every vehicle.',
                  icon: LucideIcons.searchX,
                ),
                AsyncData(:final value) => ListView.separated(
                  padding: EdgeInsets.zero,
                  itemCount: value.content.length,
                  separatorBuilder: (_, _) => const SizedBox(height: Gap.sm),
                  itemBuilder: (context, index) {
                    final vehicle = value.content[index];
                    return _CandidateRow(
                      vehicle: vehicle,
                      onPick: () => Navigator.of(context).pop(vehicle),
                    );
                  },
                ),
                AsyncError(:final error) => ErrorView(
                  failure: error is ApiException
                      ? error
                      : ApiException(message: error.toString()),
                  onRetry: () => ref.invalidate(_vehiclesProvider),
                ),
                _ => const ListSkeleton(rows: 4),
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _CandidateRow extends StatelessWidget {
  const _CandidateRow({required this.vehicle, required this.onPick});

  final Vehicle vehicle;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final surfaces = context.surfaces;

    return AppCard(
      onTap: onPick,
      padding: const EdgeInsets.symmetric(
        horizontal: Gap.md,
        vertical: Gap.md,
      ),
      semanticLabel: vehicle.vehicleNumber,
      child: Row(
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
                  style: texts.p.copyWith(fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  '${vehicle.displayName} · ${vehicle.vehicleType.label}',
                  style: texts.muted,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: Gap.sm),
          StatusChip.vehicle(vehicle.status, dense: true),
        ],
      ),
    );
  }
}

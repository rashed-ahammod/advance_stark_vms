import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/api_config.dart';
import '../config/app_theme.dart';
import '../config/design.dart';
import '../models/driver.dart';
import '../models/expiry_status.dart';
import '../models/page_response.dart';
import '../providers/api_providers.dart';
import '../repositories/api_exception.dart';
import '../widgets/app_avatar.dart';
import '../widgets/app_card.dart';
import '../widgets/countdown_badge.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_skeletons.dart';
import '../widgets/search_field.dart';

/// Who may be given this vehicle.
///
/// The list asks for active drivers who are not already holding a vehicle,
/// because those are the only ones the backend will accept: it refuses a
/// driver who is not `ACTIVE`, and refuses one who already holds another
/// vehicle. Offering them and then showing the refusal would be a worse way to
/// say the same thing.
///
/// The one rule that cannot be put in the query is the licence: there is a
/// filter for "expired" but not for "not expired", so a lapsed licence is
/// shown on the row and the row is not selectable. The reason is on it, in
/// words, rather than the row simply failing to respond.
final _candidateSearch = NotifierProvider.autoDispose<_SearchNotifier, String?>(
  _SearchNotifier.new,
);

class _SearchNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String? value) => state = value;
}

final _candidatesProvider = FutureProvider.autoDispose<PageResponse<Driver>>((
  ref,
) {
  final search = ref.watch(_candidateSearch);
  return ref.watch(driverRepositoryProvider).getDrivers(
    search: search,
    status: DriverStatus.active,
    assigned: false,
    sortBy: 'fullName',
    sortDir: 'asc',
    size: ApiConfig.defaultPageSize,
  );
});

/// Opens the picker and answers with the chosen driver, or null if the sheet
/// was dismissed.
Future<Driver?> pickDriver(
  BuildContext context, {
  required String vehicleNumber,
}) {
  return showShadSheet<Driver>(
    context: context,
    side: Layout.of(context).isCompact
        ? ShadSheetSide.bottom
        : ShadSheetSide.right,
    builder: (sheetContext) => _DriverPicker(vehicleNumber: vehicleNumber),
  );
}

class _DriverPicker extends ConsumerWidget {
  const _DriverPicker({required this.vehicleNumber});

  final String vehicleNumber;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final candidates = ref.watch(_candidatesProvider);
    final compact = Layout.of(context).isCompact;

    return ShadSheet(
      title: Text('Assign a driver to $vehicleNumber'),
      description: const Text(
        'Active drivers who are not already holding a vehicle.',
      ),
      constraints: compact ? null : const BoxConstraints(maxWidth: 520),
      child: SizedBox(
        height: compact ? 420 : double.maxFinite,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SearchField(
              placeholder: 'Search by name, phone or licence',
              onChanged: (text) =>
                  ref.read(_candidateSearch.notifier).set(text),
            ),
            const SizedBox(height: Gap.md),
            Expanded(
              child: switch (candidates) {
                AsyncData(:final value) when value.isEmpty =>
                  const EmptyState(
                    title: 'Nobody is free',
                    message:
                        'Every active driver already holds a vehicle, or none '
                        'matches this search. Releasing a driver from their '
                        'vehicle makes them available here.',
                    icon: LucideIcons.userX,
                  ),
                AsyncData(:final value) => ListView.separated(
                  padding: EdgeInsets.zero,
                  itemCount: value.content.length,
                  separatorBuilder: (_, _) => const SizedBox(height: Gap.sm),
                  itemBuilder: (context, index) {
                    final driver = value.content[index];
                    return _CandidateRow(
                      driver: driver,
                      onPick: () => Navigator.of(context).pop(driver),
                    );
                  },
                ),
                AsyncError(:final error) => ErrorView(
                  failure: error is ApiException
                      ? error
                      : ApiException(message: error.toString()),
                  onRetry: () => ref.invalidate(_candidatesProvider),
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
  const _CandidateRow({required this.driver, required this.onPick});

  final Driver driver;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    // The backend refuses a lapsed licence outright, so the row says so and
    // does nothing when pressed.
    final lapsed = driver.licenceExpiryStatus == DocumentExpiryStatus.expired;

    return AppCard(
      onTap: lapsed ? null : onPick,
      padding: const EdgeInsets.symmetric(
        horizontal: Gap.md,
        vertical: Gap.md,
      ),
      semanticLabel: lapsed
          ? '${driver.fullName}, licence expired, cannot be assigned'
          : driver.fullName,
      child: Row(
        children: [
          AppAvatar(name: driver.fullName),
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
                  lapsed
                      ? 'Licence expired - cannot be assigned'
                      : '${driver.phone} · ${driver.licenceNumber}',
                  style: texts.muted,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (driver.licenceExpiryStatus case final status?) ...[
            const SizedBox(width: Gap.sm),
            CountdownBadge(
              status: status,
              days: driver.daysUntilLicenceExpiry,
              dense: true,
            ),
          ],
        ],
      ),
    );
  }
}

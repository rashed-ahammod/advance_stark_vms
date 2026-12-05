import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/app_theme.dart';
import '../config/design.dart';
import '../config/formats.dart';
import '../models/api_meta.dart';
import '../models/expiry_status.dart';
import '../models/vehicle_document.dart';
import '../providers/document_providers.dart';
import '../providers/export_providers.dart';
import '../providers/meta_providers.dart';
import '../providers/vehicle_providers.dart' show SortDir;
import '../repositories/api_exception.dart';
import '../widgets/app_card.dart';
import '../widgets/app_page.dart';
import '../widgets/document_row.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_view.dart';
import '../widgets/export_button.dart';
import '../widgets/filter_select.dart';
import '../widgets/loading_skeletons.dart';
import '../widgets/search_field.dart';
import 'document_actions_sheet.dart';
import 'document_form_sheet.dart';
import 'vehicle_picker_sheet.dart';

/// The fleet's papers, soonest to lapse first.
///
/// Reading is fleet-wide, which is what makes "what is about to lapse"
/// answerable without opening the vehicles one at a time. Writing is not: a
/// paper is uploaded, renewed, corrected and deleted through the vehicle that
/// owns it, so adding one starts by choosing the vehicle.
///
/// The archive is a list of its own rather than a filter beside the others,
/// because that is how the backend treats it: a response is either the papers
/// in force or the ones a renewal replaced. Mixing them is how a paper that
/// lapsed two years ago and was renewed the next week keeps looking like a
/// problem.
class DocumentsScreen extends ConsumerWidget {
  const DocumentsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(documentListProvider);
    final query = ref.watch(documentQueryProvider);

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
            onRetry: () => ref.invalidate(documentListProvider),
          ),
        ),
      ),
      _ => const ListSkeleton(rows: 6),
    };

    return AppPage(
      title: 'Documents',
      subtitle: switch (list) {
        AsyncData(:final value) => _countLine(value.total, query),
        AsyncError() => 'The papers could not be loaded',
        _ => 'Loading the papers',
      },
      scrollable: false,
      actions: [
        const ExportButton(kind: ExportKind.documents),
        ShadButton(
          onPressed: () => addPaper(context, ref),
          leading: const Icon(LucideIcons.plus, size: Measure.iconSm),
          child: const Text('Add paper'),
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

  static String _countLine(int total, DocumentQuery query) {
    final noun = total == 1 ? 'paper' : 'papers';
    final where = query.archived ? 'in the archive' : 'in force';

    if (!query.isNarrowed) {
      return '${Fmt.count(total)} $noun $where';
    }
    final filters = query.activeFilters;
    return '${Fmt.count(total)} $noun $where match '
        '${filters == 1 ? 'this filter' : 'these $filters filters'}';
  }
}

/// Chooses a vehicle, then uploads a paper for it. In that order because the
/// paper belongs to the vehicle: there is no endpoint that takes one without.
Future<void> addPaper(BuildContext context, WidgetRef ref) async {
  final vehicle = await pickVehicle(
    context,
    title: 'Which vehicle is this paper for?',
    description: 'A paper is filed against one vehicle.',
  );
  final vehicleId = vehicle?.id;
  if (!context.mounted || vehicle == null || vehicleId == null) {
    return;
  }
  await showDocumentForm(
    context,
    vehicleId: vehicleId,
    mode: DocumentFormMode.upload,
    vehicleNumber: vehicle.vehicleNumber,
  );
}

class _Toolbar extends ConsumerWidget {
  const _Toolbar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = ref.watch(documentQueryProvider);
    final notifier = ref.read(documentQueryProvider.notifier);
    final meta = ref.watch(apiMetaProvider).value;
    final compact = Layout.of(context).isCompact;

    final controls = <Widget>[
      FilterSelect<DocumentType>(
        placeholder: 'Any kind',
        width: 184,
        selected: query.documentType,
        options: [for (final type in DocumentType.values) (type, type.label)],
        onChanged: notifier.setDocumentType,
      ),
      FilterSelect<DocumentExpiryStatus>(
        placeholder: 'Any state',
        width: 176,
        selected: query.expiryStatus,
        options: [
          for (final status in DocumentExpiryStatus.values)
            (status, status.label),
        ],
        onChanged: notifier.setExpiryStatus,
      ),
      SortControl(
        fields: _sortFields(meta),
        selected: query.sortBy ?? meta?.lists.documents.defaultSortBy,
        ascending: (query.sortDir ?? _defaultDir(meta)) == SortDir.asc,
        onField: (field) =>
            notifier.setSort(field, query.sortDir ?? _defaultDir(meta)),
        onDirection: () => notifier.setSort(
          query.sortBy ?? meta?.lists.documents.defaultSortBy ?? 'expiryDate',
          (query.sortDir ?? _defaultDir(meta)).opposite,
        ),
      ),
      // Two lists, not a filter: the chosen one is the question being asked.
      ShadButton.outline(
        onPressed: () => notifier.setArchived(!query.archived),
        leading: Icon(
          query.archived ? LucideIcons.fileCheck : LucideIcons.archive,
          size: Measure.iconSm,
        ),
        child: Text(query.archived ? 'Show papers in force' : 'Show archive'),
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
            placeholder: 'Search by vehicle, paper number, file or notes',
            onChanged: notifier.setSearch,
          ),
        ),
        const SizedBox(height: Gap.md),
        Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: controls),
      ],
    );
  }

  /// The backend's field names for documents, with how each reads. A field it
  /// reports that this screen has no wording for is still offered under its
  /// own name.
  static List<(String, String)> _sortFields(ApiMeta? meta) {
    const labels = {
      'id': 'Recently added',
      'documentType': 'Kind of paper',
      'documentNumber': 'Paper number',
      'issueDate': 'Issue date',
      'expiryDate': 'Expiry date',
      'fileName': 'File name',
      'fileSize': 'File size',
      'vehicleNumber': 'Vehicle',
      'uploadedAt': 'Date uploaded',
      'updatedAt': 'Last changed',
    };
    final fields = meta?.lists.documents.sortableFields ?? const <String>[];
    return [
      for (final field in fields) (field, labels[field] ?? field),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
  }

  static SortDir _defaultDir(ApiMeta? meta) {
    return meta?.lists.documents.defaultSortDir.toLowerCase() == 'desc'
        ? SortDir.desc
        : SortDir.asc;
  }
}

class _Rows extends ConsumerStatefulWidget {
  const _Rows({required this.list});

  final DocumentList list;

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
      ref.read(documentListProvider.notifier).loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.list;

    return ListView.separated(
      controller: _scroll,
      padding: const EdgeInsets.only(bottom: Gap.xxl),
      itemCount: list.documents.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: Gap.sm),
      itemBuilder: (context, index) {
        if (index == list.documents.length) {
          return _Tail(list: list);
        }
        final document = list.documents[index];
        return DocumentRow(
          document: document,
          onTap: () => showDocumentActions(context, document: document),
          onActions: () => showDocumentActions(context, document: document),
        );
      },
    );
  }
}

class _Tail extends ConsumerWidget {
  const _Tail({required this.list});

  final DocumentList list;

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
                  ref.read(documentListProvider.notifier).loadMore(),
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
            onPressed: () => ref.read(documentListProvider.notifier).loadMore(),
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

  final DocumentQuery query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(documentQueryProvider.notifier);

    if (query.isNarrowed) {
      return EmptyState(
        title: 'No paper matches',
        message: query.archived
            ? 'Nothing in the archive fits the filters as they are set.'
            : 'No paper in force fits the filters and search as they are set. '
                  'A paper that has been renewed is in the archive, not here.',
        icon: LucideIcons.searchX,
        action: ShadButton.outline(
          onPressed: notifier.clearFilters,
          child: const Text('Clear filters'),
        ),
      );
    }

    if (query.archived) {
      return EmptyState(
        title: 'The archive is empty',
        message:
            'Nothing has been renewed yet. Renewing a paper keeps the old one '
            'here, pointing at its replacement.',
        icon: LucideIcons.archive,
        action: ShadButton.outline(
          onPressed: () => notifier.setArchived(false),
          child: const Text('Show papers in force'),
        ),
      );
    }

    return EmptyState(
      title: 'No papers yet',
      message:
          'Add a registration, an insurance or a fitness certificate and this '
          'list starts answering what is about to lapse.',
      icon: LucideIcons.fileText,
      action: ShadButton(
        onPressed: () => addPaper(context, ref),
        leading: const Icon(LucideIcons.plus, size: Measure.iconSm),
        child: const Text('Add paper'),
      ),
    );
  }
}

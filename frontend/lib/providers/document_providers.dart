import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/api_config.dart';
import '../models/expiry_status.dart';
import '../models/page_response.dart';
import '../models/vehicle_document.dart';
import '../repositories/api_exception.dart';
import '../repositories/downloaded_file.dart';
import 'api_providers.dart';
import 'vehicle_providers.dart' show SortDir;

/// What the documents list is asking the server for.
///
/// Every field is a query parameter on `GET /api/documents`, the fleet-wide
/// read-only view. `archived` is not a filter like the others: the backend
/// always applies it, so a list is either the papers in force or the ones a
/// renewal has replaced, never both. That is why it is a bool with a default
/// rather than a three-state filter, and why it is not counted among the
/// filters narrowing the list.
@immutable
class DocumentQuery {
  const DocumentQuery({
    this.search,
    this.documentType,
    this.expiryStatus,
    this.vehicleId,
    this.archived = false,
    this.sortBy,
    this.sortDir,
  });

  final String? search;
  final DocumentType? documentType;
  final DocumentExpiryStatus? expiryStatus;

  /// Set when the list was opened from one vehicle, to answer "this vehicle's
  /// papers" with the same screen rather than a second one.
  final int? vehicleId;

  final bool archived;

  final String? sortBy;
  final SortDir? sortDir;

  int get activeFilters => [
    search,
    documentType,
    expiryStatus,
    vehicleId,
  ].where((value) => value != null).length;

  bool get isNarrowed => activeFilters > 0;

  DocumentQuery copyWith({
    String? search,
    DocumentType? documentType,
    DocumentExpiryStatus? expiryStatus,
    int? vehicleId,
    bool? archived,
    String? sortBy,
    SortDir? sortDir,
    bool clearSearch = false,
    bool clearType = false,
    bool clearExpiry = false,
    bool clearVehicle = false,
  }) {
    return DocumentQuery(
      search: clearSearch ? null : (search ?? this.search),
      documentType: clearType ? null : (documentType ?? this.documentType),
      expiryStatus: clearExpiry ? null : (expiryStatus ?? this.expiryStatus),
      vehicleId: clearVehicle ? null : (vehicleId ?? this.vehicleId),
      archived: archived ?? this.archived,
      sortBy: sortBy ?? this.sortBy,
      sortDir: sortDir ?? this.sortDir,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is DocumentQuery &&
        other.search == search &&
        other.documentType == documentType &&
        other.expiryStatus == expiryStatus &&
        other.vehicleId == vehicleId &&
        other.archived == archived &&
        other.sortBy == sortBy &&
        other.sortDir == sortDir;
  }

  @override
  int get hashCode => Object.hash(
    search,
    documentType,
    expiryStatus,
    vehicleId,
    archived,
    sortBy,
    sortDir,
  );
}

class DocumentQueryNotifier extends Notifier<DocumentQuery> {
  @override
  DocumentQuery build() => const DocumentQuery();

  void setSearch(String? text) {
    final trimmed = text?.trim();
    state = (trimmed == null || trimmed.isEmpty)
        ? state.copyWith(clearSearch: true)
        : state.copyWith(search: trimmed);
  }

  void setDocumentType(DocumentType? type) {
    state = type == null
        ? state.copyWith(clearType: true)
        : state.copyWith(documentType: type);
  }

  void setExpiryStatus(DocumentExpiryStatus? status) {
    state = status == null
        ? state.copyWith(clearExpiry: true)
        : state.copyWith(expiryStatus: status);
  }

  /// Narrows to one vehicle's papers, which is how the vehicle's own page
  /// hands the reader over to this screen.
  void setVehicle(int? vehicleId) {
    state = vehicleId == null
        ? state.copyWith(clearVehicle: true)
        : state.copyWith(vehicleId: vehicleId);
  }

  /// The archive is a different list, not a filter on this one.
  void setArchived(bool archived) {
    state = state.copyWith(archived: archived);
  }

  void setSort(String field, SortDir direction) {
    state = state.copyWith(sortBy: field, sortDir: direction);
  }

  /// Keeps the chosen order, and keeps whichever list is open: clearing the
  /// filters while looking at the archive should not quietly move the reader
  /// back to the current papers.
  void clearFilters() {
    state = DocumentQuery(
      archived: state.archived,
      sortBy: state.sortBy,
      sortDir: state.sortDir,
    );
  }
}

final documentQueryProvider =
    NotifierProvider<DocumentQueryNotifier, DocumentQuery>(
      DocumentQueryNotifier.new,
    );

/// The rows loaded so far, and whether the server has more.
@immutable
class DocumentList {
  const DocumentList({
    required this.documents,
    required this.hasNext,
    required this.total,
    required this.nextPage,
    this.loadingMore = false,
    this.moreFailure,
  });

  final List<VehicleDocument> documents;
  final bool hasNext;
  final int total;
  final int nextPage;
  final bool loadingMore;
  final ApiException? moreFailure;

  bool get isEmpty => documents.isEmpty;

  DocumentList copyWith({
    List<VehicleDocument>? documents,
    bool? hasNext,
    int? total,
    int? nextPage,
    bool? loadingMore,
    ApiException? moreFailure,
    bool clearFailure = false,
  }) {
    return DocumentList(
      documents: documents ?? this.documents,
      hasNext: hasNext ?? this.hasNext,
      total: total ?? this.total,
      nextPage: nextPage ?? this.nextPage,
      loadingMore: loadingMore ?? this.loadingMore,
      moreFailure: clearFailure ? null : (moreFailure ?? this.moreFailure),
    );
  }
}

/// The fleet's papers, and every change one row can make.
///
/// Reading is fleet-wide; writing is not. Uploading, renewing, correcting and
/// deleting all go through the vehicle that owns the paper, because that is
/// where the backend put them - which is also why each of those takes a
/// vehicle id here.
class DocumentListNotifier extends AsyncNotifier<DocumentList> {
  static const int _pageSize = ApiConfig.defaultPageSize;

  @override
  Future<DocumentList> build() async {
    final query = ref.watch(documentQueryProvider);
    final page = await _fetch(query, 0);
    return DocumentList(
      documents: page.content,
      hasNext: page.hasNext,
      total: page.totalElements,
      nextPage: 1,
    );
  }

  Future<PageResponse<VehicleDocument>> _fetch(DocumentQuery query, int page) {
    return ref
        .read(documentRepositoryProvider)
        .getDocuments(
          page: page,
          size: _pageSize,
          search: query.search,
          documentType: query.documentType,
          expiryStatus: query.expiryStatus,
          vehicleId: query.vehicleId,
          archived: query.archived,
          sortBy: query.sortBy,
          sortDir: query.sortDir?.wire,
        );
  }

  Future<void> loadMore() async {
    final current = state.value;
    if (current == null || !current.hasNext || current.loadingMore) {
      return;
    }

    state = AsyncData(current.copyWith(loadingMore: true, clearFailure: true));
    final query = ref.read(documentQueryProvider);

    try {
      final page = await _fetch(query, current.nextPage);
      final held = state.value ?? current;
      state = AsyncData(
        DocumentList(
          documents: [...held.documents, ...page.content],
          hasNext: page.hasNext,
          total: page.totalElements,
          nextPage: current.nextPage + 1,
        ),
      );
    } on ApiException catch (failure) {
      state = AsyncData(
        (state.value ?? current).copyWith(
          loadingMore: false,
          moreFailure: failure,
        ),
      );
    }
  }

  /// Puts a corrected paper back in the list, or reloads when the change could
  /// have moved it out of the query it was read under.
  void _replace(VehicleDocument updated, {required List<String> touched}) {
    final query = ref.read(documentQueryProvider);
    final filtered =
        (touched.contains('documentType') && query.documentType != null) ||
        (touched.contains('expiryDate') && query.expiryStatus != null);
    final reordered = query.sortBy != null && touched.contains(query.sortBy);

    // The default order is by expiry date, so a corrected expiry moves the row
    // even when the reader has chosen no order at all.
    final defaultOrderAffected =
        query.sortBy == null && touched.contains('expiryDate');

    if (filtered || reordered || defaultOrderAffected) {
      ref.invalidateSelf();
      return;
    }

    final current = state.value;
    if (current == null) {
      return;
    }
    state = AsyncData(
      current.copyWith(
        documents: [
          for (final document in current.documents)
            document.id == updated.id ? updated : document,
        ],
      ),
    );
  }

  Future<VehicleDocument> upload(
    int vehicleId, {
    required DocumentUpload details,
    required PickedBytes file,
  }) async {
    final created = await ref
        .read(documentRepositoryProvider)
        .upload(
          vehicleId,
          details: details,
          fileBytes: file.bytes,
          fileName: file.name,
          contentType: file.contentType,
        );
    ref.invalidateSelf();
    return created;
  }

  /// Renewing creates the replacement and archives the paper it replaces, in
  /// one request. Both rows change, so the list is read again rather than
  /// patched: the old one leaves the current list and joins the archive.
  Future<VehicleDocument> renew(
    int vehicleId,
    int documentId, {
    required DocumentUpload details,
    required PickedBytes file,
  }) async {
    final renewal = await ref
        .read(documentRepositoryProvider)
        .renew(
          vehicleId,
          documentId,
          details: details,
          fileBytes: file.bytes,
          fileName: file.name,
          contentType: file.contentType,
        );
    ref.invalidateSelf();
    return renewal;
  }

  /// Corrects the description. The scan is left alone: the backend has no way
  /// to replace the bytes of a paper already on file, so neither has this.
  Future<VehicleDocument> save(
    int vehicleId,
    int documentId, {
    required DocumentUpload details,
    required bool expiryChanged,
  }) async {
    final saved = await ref
        .read(documentRepositoryProvider)
        .update(vehicleId, documentId, details: details);
    _replace(
      saved,
      touched: [
        'documentType',
        'documentNumber',
        if (expiryChanged) 'expiryDate',
      ],
    );
    return saved;
  }

  /// Deleting a renewal brings back whatever it replaced: the backend clears
  /// the supersede link, so the paper before it is current again. Both lists
  /// can change, which is why this reloads rather than dropping one row.
  Future<void> delete(int vehicleId, int documentId) async {
    await ref.read(documentRepositoryProvider).delete(vehicleId, documentId);
    ref.invalidateSelf();
  }

  void refresh() => ref.invalidateSelf();
}

final documentListProvider =
    AsyncNotifierProvider<DocumentListNotifier, DocumentList>(
      DocumentListNotifier.new,
    );

/// The bytes of a file, with the name to send them under.
///
/// A small holder rather than the chooser's own type, so the notifier does not
/// depend on how the file was obtained - chosen from disk in the app, built in
/// a test.
@immutable
class PickedBytes {
  const PickedBytes({
    required this.name,
    required this.bytes,
    this.contentType,
  });

  final String name;
  final Uint8List bytes;
  final String? contentType;

  int get sizeBytes => bytes.length;
}

/// One vehicle's papers, current or archived.
///
/// Its own provider rather than the fleet list narrowed to a vehicle, because
/// the vehicle-scoped endpoint is the one the backend documents for this, and
/// it answers 404 for a vehicle that is gone - which is a different answer to
/// an empty list.
final vehicleDocumentsProvider = FutureProvider.autoDispose
    .family<PageResponse<VehicleDocument>, VehicleDocumentsRef>((
      ref,
      request,
    ) {
      return ref
          .read(documentRepositoryProvider)
          .getVehicleDocuments(
            request.vehicleId,
            archived: request.archived,
            size: request.size,
          );
    });

@immutable
class VehicleDocumentsRef {
  const VehicleDocumentsRef(
    this.vehicleId, {
    this.archived = false,
    this.size = ApiConfig.defaultPageSize,
  });

  final int vehicleId;
  final bool archived;
  final int size;

  @override
  bool operator ==(Object other) =>
      other is VehicleDocumentsRef &&
      other.vehicleId == vehicleId &&
      other.archived == archived &&
      other.size == size;

  @override
  int get hashCode => Object.hash(vehicleId, archived, size);
}

/// The scan itself, fetched only when somebody opens it.
final documentFileProvider = FutureProvider.autoDispose
    .family<DownloadedFile, DocumentFileRef>((ref, request) {
      return ref
          .read(documentRepositoryProvider)
          .downloadFile(request.vehicleId, request.documentId);
    });

@immutable
class DocumentFileRef {
  const DocumentFileRef(this.vehicleId, this.documentId);

  final int vehicleId;
  final int documentId;

  @override
  bool operator ==(Object other) =>
      other is DocumentFileRef &&
      other.vehicleId == vehicleId &&
      other.documentId == documentId;

  @override
  int get hashCode => Object.hash(vehicleId, documentId);
}

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../repositories/downloaded_file.dart';
import 'api_providers.dart';
import 'assignment_providers.dart';
import 'document_providers.dart';
import 'driver_providers.dart';
import 'file_providers.dart';
import 'maintenance_providers.dart';
import 'vehicle_providers.dart';

/// Which list is being exported.
enum ExportKind {
  vehicles('vehicles', 'Vehicles'),
  drivers('drivers', 'Drivers'),
  documents('documents', 'Papers'),
  maintenance('maintenance', 'Services'),
  assignments('assignments', 'Assignments');

  const ExportKind(this.wire, this.label);

  /// The backend's own path segment, which is also the name it dates the file
  /// with: `vehicles-2026-12-05.csv`.
  final String wire;

  final String label;
}

/// What an export answered with.
@immutable
class ExportResult {
  const ExportResult({required this.file, required this.savedAs});

  final DownloadedFile file;

  /// Where it was written, or null if the reader dismissed the save dialog.
  /// Not a failure: deciding not to keep the file is an answer.
  final String? savedAs;

  bool get kept => savedAs != null;
}

/// Takes the CSV of a list, with exactly the filters that list is showing.
///
/// The filters are read from the list's own query provider rather than passed
/// in, which is the whole point: a spreadsheet gets forwarded and acted on
/// long after the screen is closed, so a download that disagreed with the
/// screen it was taken from would be worse than no download at all.
///
/// Nothing here pages. An export is the whole filtered set - the backend takes
/// no `page` or `size` - and one that would be too large is refused with a
/// sentence naming the row count and the limit, never cut short. That refusal
/// is raised as it was written, because "narrow it with the filters" is the
/// only thing that tells the reader what to do next.
///
/// The state is which export is running, so a page can show one button busy
/// without blocking the rest.
class ExportNotifier extends Notifier<ExportKind?> {
  @override
  ExportKind? build() => null;

  bool isRunning(ExportKind kind) => state == kind;

  Future<ExportResult?> run(ExportKind kind) async {
    if (state != null) {
      return null;
    }
    state = kind;
    try {
      final file = await _fetch(kind);
      final savedAs = await ref.read(fileAccessProvider).save(
        // The server's name, dated by the server: a folder of five files all
        // called vehicles.csv tells nobody which is which.
        suggestedName: file.fileName,
        bytes: file.bytes,
      );
      return ExportResult(file: file, savedAs: savedAs);
    } finally {
      state = null;
    }
  }

  Future<DownloadedFile> _fetch(ExportKind kind) {
    final exports = ref.read(exportRepositoryProvider);

    switch (kind) {
      case ExportKind.vehicles:
        final query = ref.read(vehicleQueryProvider);
        return exports.vehicles(
          search: query.search,
          status: query.status,
          vehicleType: query.vehicleType,
          fuelType: query.fuelType,
          assigned: query.assigned,
          sortBy: query.sortBy,
          sortDir: query.sortDir?.wire,
        );
      case ExportKind.drivers:
        final query = ref.read(driverQueryProvider);
        return exports.drivers(
          search: query.search,
          status: query.status,
          licenceExpiryStatus: query.licenceExpiryStatus,
          assigned: query.assigned,
          sortBy: query.sortBy,
          sortDir: query.sortDir?.wire,
        );
      case ExportKind.documents:
        final query = ref.read(documentQueryProvider);
        return exports.documents(
          search: query.search,
          documentType: query.documentType,
          expiryStatus: query.expiryStatus,
          vehicleId: query.vehicleId,
          // Always sent, because the list is either the papers in force or the
          // archive and never both: an export of the open list that quietly
          // included the archive would double the rows.
          archived: query.archived,
          sortBy: query.sortBy,
          sortDir: query.sortDir?.wire,
        );
      case ExportKind.maintenance:
        final query = ref.read(maintenanceQueryProvider);
        return exports.maintenance(
          search: query.search,
          maintenanceType: query.maintenanceType,
          vehicleId: query.vehicleId,
          from: query.from,
          to: query.to,
          sortBy: query.sortBy,
          sortDir: query.sortDir?.wire,
        );
      case ExportKind.assignments:
        final query = ref.read(assignmentQueryProvider);
        return exports.assignments(
          search: query.search,
          vehicleId: query.vehicleId,
          driverId: query.driverId,
          active: query.active,
          from: query.from,
          to: query.to,
          sortBy: query.sortBy,
          sortDir: query.sortDir?.wire,
        );
    }
  }
}

final exportProvider = NotifierProvider<ExportNotifier, ExportKind?>(
  ExportNotifier.new,
);

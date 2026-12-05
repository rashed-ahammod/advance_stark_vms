import 'package:dio/dio.dart';
import 'package:retrofit/retrofit.dart';

import '../models/expiry_status.dart';
import '../models/driver.dart';
import '../models/json_converters.dart';
import '../models/maintenance_record.dart';
import '../models/vehicle.dart';
import '../models/vehicle_document.dart';
import '../network/export_api.dart';
import 'api_exception.dart';
import 'downloaded_file.dart';
import 'error_mapper.dart';
import 'query.dart';

/// CSV of any list, with the filters that list is showing.
///
/// Two things make this different from the other repositories. An export over
/// the server's row limit is **refused**, not truncated, and that refusal
/// arrives as JSON on an endpoint that was asked for bytes - [mapDioError]
/// digs the message out, because "this export would contain 12000 rows, which
/// is more than the limit of 10000" is the only thing that tells the user to
/// narrow the filter. And a success must actually be a CSV: anything else is
/// treated as a failure rather than written to disk as a file that will not
/// open.
class ExportRepository {
  const ExportRepository(this._api);

  final ExportApi _api;

  Future<DownloadedFile> vehicles({
    String? search,
    VehicleStatus? status,
    VehicleType? vehicleType,
    FuelType? fuelType,
    int? driverId,
    bool? assigned,
    String? sortBy,
    String? sortDir,
  }) {
    return _csv(
      'vehicles',
      () => _api.exportVehicles(
        search: trimmedOrNull(search),
        status: status?.wire,
        vehicleType: vehicleType?.wire,
        fuelType: fuelType?.wire,
        driverId: driverId,
        assigned: assigned,
        sortBy: sortBy,
        sortDir: sortDir,
      ),
    );
  }

  Future<DownloadedFile> drivers({
    String? search,
    DriverStatus? status,
    DocumentExpiryStatus? licenceExpiryStatus,
    bool? assigned,
    String? sortBy,
    String? sortDir,
  }) {
    return _csv(
      'drivers',
      () => _api.exportDrivers(
        search: trimmedOrNull(search),
        status: status?.wire,
        licenceExpiryStatus: licenceExpiryStatus?.wire,
        assigned: assigned,
        sortBy: sortBy,
        sortDir: sortDir,
      ),
    );
  }

  Future<DownloadedFile> documents({
    String? search,
    DocumentType? documentType,
    DocumentExpiryStatus? expiryStatus,
    int? vehicleId,
    bool? archived,
    String? sortBy,
    String? sortDir,
  }) {
    return _csv(
      'documents',
      () => _api.exportDocuments(
        search: trimmedOrNull(search),
        documentType: documentType?.wire,
        expiryStatus: expiryStatus?.wire,
        vehicleId: vehicleId,
        archived: archived,
        sortBy: sortBy,
        sortDir: sortDir,
      ),
    );
  }

  Future<DownloadedFile> maintenance({
    String? search,
    MaintenanceType? maintenanceType,
    int? vehicleId,
    DateTime? from,
    DateTime? to,
    String? sortBy,
    String? sortDir,
  }) {
    return _csv(
      'maintenance',
      () => _api.exportMaintenance(
        search: trimmedOrNull(search),
        maintenanceType: maintenanceType?.wire,
        vehicleId: vehicleId,
        from: from == null ? null : apiDay(from),
        to: to == null ? null : apiDay(to),
        sortBy: sortBy,
        sortDir: sortDir,
      ),
    );
  }

  Future<DownloadedFile> assignments({
    String? search,
    int? vehicleId,
    int? driverId,
    bool? active,
    DateTime? from,
    DateTime? to,
    String? sortBy,
    String? sortDir,
  }) {
    return _csv(
      'assignments',
      () => _api.exportAssignments(
        search: trimmedOrNull(search),
        vehicleId: vehicleId,
        driverId: driverId,
        active: active,
        from: from == null ? null : apiDay(from),
        to: to == null ? null : apiDay(to),
        sortBy: sortBy,
        sortDir: sortDir,
      ),
    );
  }

  Future<DownloadedFile> _csv(
    String name,
    Future<HttpResponse<List<int>>> Function() call,
  ) async {
    final HttpResponse<List<int>> response;
    try {
      response = await call();
    } on DioException catch (error) {
      throw mapDioError(error, subject: 'export');
    }

    final contentType = response.response.headers.value('content-type') ?? '';
    if (!contentType.contains('text/csv')) {
      throw ApiException(
        message: 'The server answered with $contentType instead of a CSV '
            'file. Nothing was saved.',
        statusCode: response.response.statusCode,
      );
    }

    return DownloadedFile.fromResponse(
      response.response,
      response.data,
      fallbackName: '$name.csv',
    );
  }
}

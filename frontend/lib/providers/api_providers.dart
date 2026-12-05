import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/assignment_api.dart';
import '../network/auth_api.dart';
import '../network/dashboard_api.dart';
import '../network/dio_client.dart';
import '../network/document_api.dart';
import '../network/driver_api.dart';
import '../network/export_api.dart';
import '../network/maintenance_api.dart';
import '../network/meta_api.dart';
import '../network/photo_api.dart';
import '../network/vehicle_api.dart';
import '../repositories/assignment_repository.dart';
import '../repositories/auth_repository.dart';
import '../repositories/dashboard_repository.dart';
import '../repositories/document_repository.dart';
import '../repositories/driver_repository.dart';
import '../repositories/export_repository.dart';
import '../repositories/maintenance_repository.dart';
import '../repositories/meta_repository.dart';
import '../repositories/photo_repository.dart';
import '../repositories/vehicle_repository.dart';
import 'auth_providers.dart';

/// The one HTTP client the whole app shares.
///
/// Two wires run out of it. The token is read lazily on every request, so the
/// newest one is always attached without rebuilding anything. And a `401`
/// clears the session, which wakes `AuthNotifier` and returns the app to the
/// login screen - Dio never touches the auth state itself, so there is one
/// path out of a dead session rather than one per screen.
final dioProvider = Provider<Dio>((ref) {
  final dio = createDioClient(
    readToken: () => ref.read(sessionStoreProvider).token,
    onUnauthorized: () => ref.read(sessionStoreProvider).clear(),
  );
  ref.onDispose(dio.close);
  return dio;
});

// The generated clients. One line each; everything about how a call is made
// lives in lib/network.

final authApiProvider = Provider<AuthApi>(
  (ref) => AuthApi(ref.watch(dioProvider)),
);

final metaApiProvider = Provider<MetaApi>(
  (ref) => MetaApi(ref.watch(dioProvider)),
);

final vehicleApiProvider = Provider<VehicleApi>(
  (ref) => VehicleApi(ref.watch(dioProvider)),
);

final driverApiProvider = Provider<DriverApi>(
  (ref) => DriverApi(ref.watch(dioProvider)),
);

final documentApiProvider = Provider<DocumentApi>(
  (ref) => DocumentApi(ref.watch(dioProvider)),
);

final maintenanceApiProvider = Provider<MaintenanceApi>(
  (ref) => MaintenanceApi(ref.watch(dioProvider)),
);

final assignmentApiProvider = Provider<AssignmentApi>(
  (ref) => AssignmentApi(ref.watch(dioProvider)),
);

final dashboardApiProvider = Provider<DashboardApi>(
  (ref) => DashboardApi(ref.watch(dioProvider)),
);

final photoApiProvider = Provider<PhotoApi>(
  (ref) => PhotoApi(ref.watch(dioProvider)),
);

final exportApiProvider = Provider<ExportApi>(
  (ref) => ExportApi(ref.watch(dioProvider)),
);

// The repositories. A screen reads one of these, never an API directly, so
// every failure it can see is an ApiException.

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref.watch(authApiProvider)),
);

final metaRepositoryProvider = Provider<MetaRepository>(
  (ref) => MetaRepository(ref.watch(metaApiProvider)),
);

final vehicleRepositoryProvider = Provider<VehicleRepository>(
  (ref) => VehicleRepository(ref.watch(vehicleApiProvider)),
);

final driverRepositoryProvider = Provider<DriverRepository>(
  (ref) => DriverRepository(ref.watch(driverApiProvider)),
);

final documentRepositoryProvider = Provider<DocumentRepository>(
  (ref) => DocumentRepository(ref.watch(documentApiProvider)),
);

final maintenanceRepositoryProvider = Provider<MaintenanceRepository>(
  (ref) => MaintenanceRepository(ref.watch(maintenanceApiProvider)),
);

final assignmentRepositoryProvider = Provider<AssignmentRepository>(
  (ref) => AssignmentRepository(ref.watch(assignmentApiProvider)),
);

final dashboardRepositoryProvider = Provider<DashboardRepository>(
  (ref) => DashboardRepository(ref.watch(dashboardApiProvider)),
);

final photoRepositoryProvider = Provider<PhotoRepository>(
  (ref) => PhotoRepository(ref.watch(photoApiProvider)),
);

final exportRepositoryProvider = Provider<ExportRepository>(
  (ref) => ExportRepository(ref.watch(exportApiProvider)),
);

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/core_providers.dart';
import 'data/datasources/active_ride_local_data_source.dart';
import 'data/datasources/ride_realtime_data_source.dart';
import 'data/datasources/ride_remote_data_source.dart';
import 'data/repositories/ride_repository_impl.dart';
import 'domain/repositories/ride_repository.dart';
import 'domain/usecases/ride_usecases.dart';

final rideRepositoryProvider = Provider<RideRepository>(
  (ref) => RideRepositoryImpl(
    remote: RideRemoteDataSource(ref.watch(apiClientProvider)),
    realtime: RideRealtimeDataSource(ref.watch(realtimeClientProvider)),
    local: ActiveRideLocalDataSource(ref.watch(sharedPreferencesProvider)),
  ),
);

final getFareEstimateProvider =
    Provider((ref) => GetFareEstimate(ref.watch(rideRepositoryProvider)));
final requestRideProvider = Provider((ref) => RequestRide(ref.watch(rideRepositoryProvider)));
final cancelRideProvider = Provider((ref) => CancelRide(ref.watch(rideRepositoryProvider)));
final getRideProvider = Provider((ref) => GetRide(ref.watch(rideRepositoryProvider)));
final watchRideProvider = Provider((ref) => WatchRide(ref.watch(rideRepositoryProvider)));
final getNearbyDriversProvider =
    Provider((ref) => GetNearbyDrivers(ref.watch(rideRepositoryProvider)));

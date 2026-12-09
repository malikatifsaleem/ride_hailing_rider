import 'package:uuid/uuid.dart';

import '../../../../core/geo/geo_point.dart';
import '../../../../core/realtime/realtime_connection_status.dart';
import '../../../../core/utils/result.dart';
import '../../domain/entities/driver.dart';
import '../../domain/entities/fare_estimate.dart';
import '../../domain/entities/ride.dart';
import '../../domain/entities/ride_event.dart';
import '../../domain/repositories/ride_repository.dart';
import '../datasources/active_ride_local_data_source.dart';
import '../datasources/ride_realtime_data_source.dart';
import '../datasources/ride_remote_data_source.dart';

class RideRepositoryImpl implements RideRepository {
  RideRepositoryImpl({
    required RideRemoteDataSource remote,
    required RideRealtimeDataSource realtime,
    required ActiveRideLocalDataSource local,
    Uuid uuid = const Uuid(),
  })  : _remote = remote,
        _realtime = realtime,
        _local = local,
        _uuid = uuid;

  final RideRemoteDataSource _remote;
  final RideRealtimeDataSource _realtime;
  final ActiveRideLocalDataSource _local;
  final Uuid _uuid;

  @override
  Future<Result<FareEstimate>> estimateFare({
    required GeoPoint pickup,
    required GeoPoint destination,
  }) =>
      guardResult(() => _remote.estimate(pickup: pickup, destination: destination));

  @override
  Future<Result<Ride>> requestRide(RideRequest request) =>
      guardResult(() => _remote.createRide(request));

  @override
  Future<Result<Ride>> getRide(String rideId) => guardResult(() => _remote.getRide(rideId));

  @override
  Future<Result<Ride>> cancelRide(String rideId, {String? reason}) => guardResult(
        // Cancel is naturally idempotent server-side; the key additionally
        // makes it safe for the retry interceptor to repeat the POST.
        () => _remote.cancelRide(rideId, reason: reason, idempotencyKey: _uuid.v4()),
      );

  @override
  Future<Result<List<NearbyDriver>>> nearbyDrivers(
    GeoPoint around, {
    RideCategory? category,
  }) =>
      guardResult(() => _remote.nearbyDrivers(around, category: category));

  @override
  Stream<RideEvent> watchRide(String rideId) => _realtime.watchRide(rideId);

  @override
  Stream<RealtimeConnectionStatus> get realtimeStatus => _realtime.status;

  @override
  Future<void> reconnectRealtime({bool force = false}) => _realtime.reconnect(force: force);

  @override
  Future<String?> activeRideId() async => _local.read();

  @override
  Future<void> saveActiveRideId(String rideId) => _local.save(rideId);

  @override
  Future<void> clearActiveRideId() => _local.clear();
}

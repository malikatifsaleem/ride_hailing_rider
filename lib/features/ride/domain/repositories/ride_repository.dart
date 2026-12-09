import '../../../../core/geo/geo_point.dart';
import '../../../../core/realtime/realtime_connection_status.dart';
import '../../../../core/utils/result.dart';
import '../entities/driver.dart';
import '../entities/fare_estimate.dart';
import '../entities/ride.dart';
import '../entities/ride_event.dart';

abstract interface class RideRepository {
  Future<Result<FareEstimate>> estimateFare({
    required GeoPoint pickup,
    required GeoPoint destination,
  });

  Future<Result<Ride>> requestRide(RideRequest request);

  Future<Result<Ride>> getRide(String rideId);

  Future<Result<Ride>> cancelRide(String rideId, {String? reason});

  Future<Result<List<NearbyDriver>>> nearbyDrivers(
    GeoPoint around, {
    RideCategory? category,
  });

  Stream<RideEvent> watchRide(String rideId);

  Stream<RealtimeConnectionStatus> get realtimeStatus;

  Future<void> reconnectRealtime({bool force = false});

  // Active ride persistence (restores the ride after a cold start).
  Future<String?> activeRideId();
  Future<void> saveActiveRideId(String rideId);
  Future<void> clearActiveRideId();
}

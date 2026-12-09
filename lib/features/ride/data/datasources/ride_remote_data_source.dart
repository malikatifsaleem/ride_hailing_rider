import '../../../../core/geo/geo_point.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/json_reader.dart';
import '../../domain/entities/driver.dart';
import '../../domain/entities/fare_estimate.dart';
import '../../domain/entities/ride.dart';
import '../dtos/ride_dtos.dart';

class RideRemoteDataSource {
  RideRemoteDataSource(this._api);

  final ApiClient _api;

  Future<FareEstimate> estimate({
    required GeoPoint pickup,
    required GeoPoint destination,
  }) async {
    final json = await _api.post(
      '/api/rides/estimate',
      body: EstimateRequestDto(pickup: pickup, destination: destination).toJson(),
      safeToRetry: true, // a quote has no side effects
    );
    return FareEstimateDto.fromJson(json).toDomain();
  }

  Future<Ride> createRide(RideRequest request) async {
    final json = await _api.post(
      '/api/rides',
      body: CreateRideRequestDto(request).toJson(),
      idempotencyKey: request.idempotencyKey,
    );
    return RideDto.fromJson(json).toDomain();
  }

  Future<Ride> getRide(String id) async =>
      RideDto.fromJson(await _api.get('/api/rides/${Uri.encodeComponent(id)}')).toDomain();

  Future<Ride> cancelRide(String id, {String? reason, required String idempotencyKey}) async {
    final json = await _api.post(
      '/api/rides/${Uri.encodeComponent(id)}/cancel',
      body: {'reason': ?reason},
      idempotencyKey: idempotencyKey,
    );
    return RideDto.fromJson(json).toDomain();
  }

  Future<List<NearbyDriver>> nearbyDrivers(
    GeoPoint around, {
    RideCategory? category,
    int radiusMeters = 4000,
  }) async {
    final json = await _api.get('/api/drivers/nearby', query: {
      'lat': around.lat,
      'lng': around.lng,
      'radius': radiusMeters,
      'category': ?category?.wireName,
    });
    return json
        .requireObjectList('drivers')
        .map(DriverDto.nearbyFromJson)
        .whereType<NearbyDriver>()
        .toList(growable: false);
  }
}

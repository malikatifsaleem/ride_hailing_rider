import '../../../../core/network/json_reader.dart';
import '../../domain/entities/ride_event.dart';
import 'ride_dtos.dart';

class RideEventDto {
  const RideEventDto({
    required this.id,
    required this.rideId,
    required this.type,
    required this.version,
    required this.occurredAt,
    required this.data,
  });

  factory RideEventDto.fromJson(Json json) => RideEventDto(
        id: json.requireString('id'),
        rideId: json.requireString('rideId'),
        type: json.requireString('type'),
        version: json.requireInt('version'),
        occurredAt: json.requireDateTime('occurredAt'),
        data: json.requireObject('data'),
      );

  final String id;
  final String rideId;
  final String type;
  final int version;
  final DateTime occurredAt;
  final Json data;

  Duration? get _eta {
    final seconds = data.optionalInt('etaSeconds');
    return seconds == null ? null : Duration(seconds: seconds);
  }

  RideEvent? toDomain() => switch (type) {
        'ride.snapshot' => RideSnapshotEvent(
            ride: RideDto(data.requireObject('ride')).toDomain(),
            occurredAt: occurredAt,
          ),
        'ride.status_changed' => RideStatusChangedEvent(
            rideId: rideId,
            version: version,
            occurredAt: occurredAt,
            status: RideStatusDto.fromJson(data),
            eta: _eta,
          ),
        'driver.assigned' => DriverAssignedEvent(
            rideId: rideId,
            version: version,
            occurredAt: occurredAt,
            driver: DriverDto.fromJson(data.requireObject('driver')),
            location: DriverDto.locationFromJson(data.requireObject('driverLocation')),
            eta: _eta,
          ),
        'driver.location' => DriverLocationUpdatedEvent(
            rideId: rideId,
            version: version,
            occurredAt: occurredAt,
            location: DriverDto.locationFromJson(data.requireObject('location')),
            eta: _eta,
          ),
        'driver.cancelled' => DriverCancelledEvent(
            rideId: rideId,
            version: version,
            occurredAt: occurredAt,
            reason: data.optionalString('reason') ?? 'Your driver cancelled.',
          ),
        'ride.completed' => RideCompletedEvent(
            rideId: rideId,
            version: version,
            occurredAt: occurredAt,
            finalFare: FareBreakdownDto.fromJson(data.requireObject('finalFare')),
          ),
        'ride.cancelled' => RideCancelledEvent(
            rideId: rideId,
            version: version,
            occurredAt: occurredAt,
            cancellation: CancellationDto.fromJson(data.requireObject('cancellation')),
            finalFare: switch (data.optionalObject('finalFare')) {
              final Json fare => FareBreakdownDto.fromJson(fare),
              null => null,
            },
          ),
        _ => null,
      };
}

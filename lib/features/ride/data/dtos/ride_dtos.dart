import '../../../../core/error/exceptions.dart';
import '../../../../core/geo/geo_point.dart';
import '../../../../core/network/json_reader.dart';
import '../../../location/domain/entities/place.dart';
import '../../domain/entities/driver.dart';
import '../../domain/entities/fare_estimate.dart';
import '../../domain/entities/money.dart';
import '../../domain/entities/ride.dart';
import '../../domain/entities/ride_status.dart';

// -----------------------------------------------------------------------------
// Requests
// -----------------------------------------------------------------------------

class PlaceRequestDto {
  const PlaceRequestDto(this.place);
  final Place place;

  Json toJson() => {
        'lat': place.location.lat,
        'lng': place.location.lng,
        'name': place.name,
        'address': place.address,
      };
}

class EstimateRequestDto {
  const EstimateRequestDto({required this.pickup, required this.destination});
  final GeoPoint pickup;
  final GeoPoint destination;

  Json toJson() => {
        'pickup': GeoPointDto.toJson(pickup),
        'destination': GeoPointDto.toJson(destination),
      };
}

class CreateRideRequestDto {
  const CreateRideRequestDto(this.request);
  final RideRequest request;

  Json toJson() => {
        'estimateId': request.estimateId,
        'category': request.category.wireName,
        'paymentMethod': request.paymentMethod.wireName,
        'pickup': PlaceRequestDto(request.pickup).toJson(),
        'destination': PlaceRequestDto(request.destination).toJson(),
      };
}

// -----------------------------------------------------------------------------
// Responses
// -----------------------------------------------------------------------------

abstract final class GeoPointDto {
  static GeoPoint fromJson(Json json) {
    final lat = json.requireDouble('lat');
    final lng = json.requireDouble('lng');
    if (lat.abs() > 90 || lng.abs() > 180) {
      throw BadResponseException('Coordinate out of range: $lat,$lng');
    }
    return GeoPoint(lat, lng);
  }

  static Json toJson(GeoPoint p) => {'lat': p.lat, 'lng': p.lng};

  static List<GeoPoint> listFromJson(Json json, String key) =>
      json.requireObjectList(key).map(fromJson).toList(growable: false);
}

abstract final class MoneyDto {
  static Money fromMinor(Json json, String key, String currency) =>
      Money(json.requireInt(key), currency);

  static FareRange rangeFromJson(Json json) {
    final currency = json.requireString('currency');
    final range = FareRange(
      min: Money(json.requireInt('minAmount'), currency),
      max: Money(json.requireInt('maxAmount'), currency),
    );
    if (range.min.minorUnits < 0 || range.max.minorUnits < range.min.minorUnits) {
      throw const BadResponseException('Invalid fare range');
    }
    return range;
  }
}

class RideOptionDto {
  const RideOptionDto(this.json);
  final Json json;

  RideOption? toDomain() {
    final category = RideCategory.fromWire(json.requireString('category'));
    if (category == null) return null;
    final eta = json.optionalInt('pickupEtaSeconds');
    return RideOption(
      category: category,
      displayName: json.requireString('displayName'),
      description: json.optionalString('description') ?? '',
      capacity: json.requireInt('capacity'),
      fare: MoneyDto.rangeFromJson(json.requireObject('fare')),
      available: json.requireBool('available'),
      surgeMultiplier: json.optionalDouble('surgeMultiplier') ?? 1.0,
      nearbyDrivers: json.optionalInt('nearbyDrivers') ?? 0,
      pickupEta: eta == null ? null : Duration(seconds: eta),
    );
  }
}

class FareEstimateDto {
  const FareEstimateDto(this.json);
  factory FareEstimateDto.fromJson(Json json) => FareEstimateDto(json);
  final Json json;

  FareEstimate toDomain() => FareEstimate(
        id: json.requireString('estimateId'),
        expiresAt: json.requireDateTime('expiresAt'),
        distanceMeters: json.requireInt('distanceMeters'),
        tripDuration: Duration(seconds: json.requireInt('durationSeconds')),
        route: GeoPointDto.listFromJson(json, 'route'),
        options: json
            .requireObjectList('options')
            .map((o) => RideOptionDto(o).toDomain())
            .whereType<RideOption>()
            .toList(growable: false),
      );
}

abstract final class DriverDto {
  static Driver fromJson(Json json) {
    final vehicle = json.requireObject('vehicle');
    return Driver(
      id: json.requireString('id'),
      name: json.requireString('name'),
      rating: json.requireDouble('rating'),
      phone: json.requireString('phone'),
      photoUrl: json.optionalString('photoUrl'),
      vehicle: Vehicle(
        make: vehicle.requireString('make'),
        model: vehicle.requireString('model'),
        color: vehicle.requireString('color'),
        plate: vehicle.requireString('plate'),
      ),
    );
  }

  static DriverLocation locationFromJson(Json json) => DriverLocation(
        point: GeoPointDto.fromJson(json),
        heading: json.optionalDouble('heading') ?? 0,
      );

  static NearbyDriver? nearbyFromJson(Json json) {
    final category = RideCategory.fromWire(json.requireString('category'));
    if (category == null) return null;
    return NearbyDriver(
      id: json.requireString('id'),
      category: category,
      location: DriverLocation(
        point: GeoPointDto.fromJson(json.requireObject('location')),
        heading: json.optionalDouble('heading') ?? 0,
      ),
      eta: Duration(seconds: json.requireInt('etaSeconds')),
    );
  }
}

abstract final class FareBreakdownDto {
  static FareBreakdown fromJson(Json json) {
    final currency = json.requireString('currency');
    Money m(String key) => Money(json.optionalInt(key) ?? 0, currency);
    return FareBreakdown(
      baseFare: m('baseFare'),
      distanceFare: m('distanceFare'),
      timeFare: m('timeFare'),
      surgeAmount: m('surgeAmount'),
      minimumFareAdjustment: m('minimumFareAdjustment'),
      bookingFee: m('bookingFee'),
      cancellationFee: m('cancellationFee'),
      total: MoneyDto.fromMinor(json, 'total', currency),
      surgeMultiplier: json.optionalDouble('surgeMultiplier') ?? 1.0,
      distanceMeters: json.optionalInt('distanceMeters') ?? 0,
      duration: Duration(seconds: json.optionalInt('durationSeconds') ?? 0),
    );
  }
}

abstract final class CancellationDto {
  static RideCancellation fromJson(Json json, {String currency = 'AED'}) {
    final fee = json.optionalInt('fee');
    return RideCancellation(
      by: CancelledBy.fromWire(json.requireString('by')),
      reason: json.requireString('reason'),
      fee: fee == null || fee == 0 ? null : Money(fee, currency),
    );
  }
}

abstract final class RideStatusDto {
  static RideStatus fromJson(Json json, [String key = 'status']) {
    final raw = json.requireString(key);
    final status = RideStatus.fromWire(raw);
    if (status == null) throw BadResponseException('Unknown ride status "$raw"');
    return status;
  }
}

class RideDto {
  const RideDto(this.json);
  factory RideDto.fromJson(Json json) => RideDto(json);
  final Json json;

  static Place _place(Json json, String role) {
    final point = GeoPointDto.fromJson(json);
    final name = json.optionalString('name') ?? json.optionalString('address') ?? role;
    return Place(
      id: '${role}_${point.lat.toStringAsFixed(5)}_${point.lng.toStringAsFixed(5)}',
      name: name,
      address: json.optionalString('address') ?? name,
      location: point,
    );
  }

  Ride toDomain() {
    final category = RideCategory.fromWire(json.requireString('category'));
    if (category == null) throw const BadResponseException('Unknown ride category');
    final fareEstimate = MoneyDto.rangeFromJson(json.requireObject('fareEstimate'));
    final driverJson = json.optionalObject('driver');
    final locationJson = json.optionalObject('driverLocation');
    final finalFareJson = json.optionalObject('finalFare');
    final cancellationJson = json.optionalObject('cancellation');
    final eta = json.optionalInt('etaSeconds');
    return Ride(
      id: json.requireString('id'),
      status: RideStatusDto.fromJson(json),
      version: json.requireInt('version'),
      category: category,
      paymentMethod: PaymentMethod.fromWire(json.optionalString('paymentMethod') ?? 'cash'),
      pickup: _place(json.requireObject('pickup'), 'pickup'),
      destination: _place(json.requireObject('destination'), 'destination'),
      route: GeoPointDto.listFromJson(json, 'route'),
      distanceMeters: json.requireInt('distanceMeters'),
      tripDuration: Duration(seconds: json.requireInt('durationSeconds')),
      fareEstimate: fareEstimate,
      createdAt: json.requireDateTime('createdAt'),
      updatedAt: json.requireDateTime('updatedAt'),
      driver: driverJson == null ? null : DriverDto.fromJson(driverJson),
      driverLocation: locationJson == null ? null : DriverDto.locationFromJson(locationJson),
      eta: eta == null ? null : Duration(seconds: eta),
      finalFare: finalFareJson == null ? null : FareBreakdownDto.fromJson(finalFareJson),
      cancellation: cancellationJson == null
          ? null
          : CancellationDto.fromJson(cancellationJson, currency: fareEstimate.min.currency),
    );
  }
}

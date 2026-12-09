import 'package:ride_hailing_rider/core/geo/geo_point.dart';
import 'package:ride_hailing_rider/features/location/domain/entities/place.dart';
import 'package:ride_hailing_rider/features/ride/domain/entities/driver.dart';
import 'package:ride_hailing_rider/features/ride/domain/entities/fare_estimate.dart';
import 'package:ride_hailing_rider/features/ride/domain/entities/money.dart';
import 'package:ride_hailing_rider/features/ride/domain/entities/ride.dart';
import 'package:ride_hailing_rider/features/ride/domain/entities/ride_event.dart';
import 'package:ride_hailing_rider/features/ride/domain/entities/ride_status.dart';

const pickupPlace = Place(
  id: 'p_burj_khalifa',
  name: 'Burj Khalifa',
  address: 'Downtown Dubai',
  location: GeoPoint(25.1972, 55.2744),
);

const destinationPlace = Place(
  id: 'p_marina',
  name: 'Dubai Marina Walk',
  address: 'Dubai Marina',
  location: GeoPoint(25.0805, 55.1403),
);

Money aed(int minor) => Money(minor, 'AED');

RideOption option(
  RideCategory category, {
  int min = 4000,
  int max = 4600,
  bool available = true,
  double surge = 1.0,
  Duration? eta = const Duration(minutes: 3),
}) =>
    RideOption(
      category: category,
      displayName: category.name[0].toUpperCase() + category.name.substring(1),
      description: '${category.name} rides',
      capacity: category == RideCategory.xl ? 6 : 4,
      fare: FareRange(min: aed(min), max: aed(max)),
      available: available,
      surgeMultiplier: surge,
      nearbyDrivers: available ? 3 : 0,
      pickupEta: eta,
    );

FareEstimate estimate({
  String id = 'est_1',
  DateTime? expiresAt,
  List<RideOption>? options,
}) =>
    FareEstimate(
      id: id,
      expiresAt: expiresAt ?? DateTime.now().add(const Duration(minutes: 5)),
      distanceMeters: 18000,
      tripDuration: const Duration(minutes: 30),
      route: [pickupPlace.location, destinationPlace.location],
      options: options ??
          [
            option(RideCategory.economy, min: 4000, max: 4600),
            option(RideCategory.comfort, min: 5200, max: 6000),
          ],
    );

const testDriver = Driver(
  id: 'drv_1',
  name: 'Ahmed K.',
  rating: 4.9,
  phone: '+971500000001',
  vehicle: Vehicle(make: 'Toyota', model: 'Camry', color: 'White', plate: 'A 12345'),
);

const driverLocation = DriverLocation(point: GeoPoint(25.20, 55.28), heading: 90);

const finalFare = FareBreakdown(
  baseFare: Money(500, 'AED'),
  distanceFare: Money(3240, 'AED'),
  timeFare: Money(900, 'AED'),
  surgeAmount: Money(0, 'AED'),
  minimumFareAdjustment: Money(0, 'AED'),
  bookingFee: Money(300, 'AED'),
  cancellationFee: Money(0, 'AED'),
  total: Money(4950, 'AED'),
  surgeMultiplier: 1.0,
  distanceMeters: 18000,
  duration: Duration(minutes: 30),
);

Ride ride({
  String id = 'ride_1',
  RideStatus status = RideStatus.requested,
  int version = 1,
  Driver? driver,
  DriverLocation? location,
  Duration? eta,
  FareBreakdown? fare,
}) =>
    Ride(
      id: id,
      status: status,
      version: version,
      category: RideCategory.economy,
      paymentMethod: PaymentMethod.cash,
      pickup: pickupPlace,
      destination: destinationPlace,
      route: [pickupPlace.location, destinationPlace.location],
      distanceMeters: 18000,
      tripDuration: const Duration(minutes: 30),
      fareEstimate: FareRange(min: aed(4000), max: aed(4600)),
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
      driver: driver,
      driverLocation: location,
      eta: eta,
      finalFare: fare,
    );

final _t = DateTime.utc(2026, 1, 1, 12);

RideStatusChangedEvent statusEvent(RideStatus status, int version, {String rideId = 'ride_1', Duration? eta}) =>
    RideStatusChangedEvent(rideId: rideId, version: version, occurredAt: _t, status: status, eta: eta);

DriverAssignedEvent assignedEvent(int version, {String rideId = 'ride_1'}) => DriverAssignedEvent(
      rideId: rideId,
      version: version,
      occurredAt: _t,
      driver: testDriver,
      location: driverLocation,
      eta: const Duration(minutes: 4),
    );

DriverLocationUpdatedEvent locationEvent(int version, {double lat = 25.21, Duration? eta}) =>
    DriverLocationUpdatedEvent(
      rideId: 'ride_1',
      version: version,
      occurredAt: _t,
      location: DriverLocation(point: GeoPoint(lat, 55.28)),
      eta: eta ?? const Duration(minutes: 2),
    );

DriverCancelledEvent driverCancelledEvent(int version) => DriverCancelledEvent(
      rideId: 'ride_1',
      version: version,
      occurredAt: _t,
      reason: 'Your driver had to cancel.',
    );

RideCompletedEvent completedEvent(int version) =>
    RideCompletedEvent(rideId: 'ride_1', version: version, occurredAt: _t, finalFare: finalFare);

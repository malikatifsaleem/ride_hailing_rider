import 'package:equatable/equatable.dart';

import '../../../../core/geo/geo_point.dart';
import '../../../location/domain/entities/place.dart';
import 'driver.dart';
import 'fare_estimate.dart';
import 'money.dart';
import 'ride_status.dart';

enum PaymentMethod {
  cash('cash', 'Cash'),
  card('card', 'Visa •••• 4242'),
  wallet('wallet', 'Wallet');

  const PaymentMethod(this.wireName, this.label);

  final String wireName;
  final String label;

  static PaymentMethod fromWire(String value) =>
      values.firstWhere((p) => p.wireName == value, orElse: () => cash);
}

enum CancelledBy {
  rider,
  driver,
  system;

  static CancelledBy fromWire(String value) =>
      values.firstWhere((c) => c.name == value, orElse: () => system);
}

class RideCancellation extends Equatable {
  const RideCancellation({required this.by, required this.reason, this.fee});

  final CancelledBy by;
  final String reason;
  final Money? fee;

  @override
  List<Object?> get props => [by, reason, fee];
}

class Ride extends Equatable {
  const Ride({
    required this.id,
    required this.status,
    required this.version,
    required this.category,
    required this.paymentMethod,
    required this.pickup,
    required this.destination,
    required this.route,
    required this.distanceMeters,
    required this.tripDuration,
    required this.fareEstimate,
    required this.createdAt,
    required this.updatedAt,
    this.driver,
    this.driverLocation,
    this.eta,
    this.finalFare,
    this.cancellation,
  });

  final String id;
  final RideStatus status;
  final int version;
  final RideCategory category;
  final PaymentMethod paymentMethod;
  final Place pickup;
  final Place destination;
  final List<GeoPoint> route;
  final int distanceMeters;
  final Duration tripDuration;
  final FareRange fareEstimate;
  final DateTime createdAt;
  final DateTime updatedAt;
  final Driver? driver;
  final DriverLocation? driverLocation;

  final Duration? eta;
  final FareBreakdown? finalFare;
  final RideCancellation? cancellation;

  static const _unset = Object();

  Ride copyWith({
    RideStatus? status,
    int? version,
    DateTime? updatedAt,
    Object? driver = _unset,
    Object? driverLocation = _unset,
    Object? eta = _unset,
    Object? finalFare = _unset,
    Object? cancellation = _unset,
  }) {
    return Ride(
      id: id,
      status: status ?? this.status,
      version: version ?? this.version,
      category: category,
      paymentMethod: paymentMethod,
      pickup: pickup,
      destination: destination,
      route: route,
      distanceMeters: distanceMeters,
      tripDuration: tripDuration,
      fareEstimate: fareEstimate,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      driver: identical(driver, _unset) ? this.driver : driver as Driver?,
      driverLocation: identical(driverLocation, _unset)
          ? this.driverLocation
          : driverLocation as DriverLocation?,
      eta: identical(eta, _unset) ? this.eta : eta as Duration?,
      finalFare: identical(finalFare, _unset) ? this.finalFare : finalFare as FareBreakdown?,
      cancellation: identical(cancellation, _unset)
          ? this.cancellation
          : cancellation as RideCancellation?,
    );
  }

  @override
  List<Object?> get props => [
        id,
        status,
        version,
        category,
        paymentMethod,
        pickup,
        destination,
        route,
        distanceMeters,
        tripDuration,
        fareEstimate,
        createdAt,
        updatedAt,
        driver,
        driverLocation,
        eta,
        finalFare,
        cancellation,
      ];
}

class RideRequest extends Equatable {
  const RideRequest({
    required this.estimateId,
    required this.category,
    required this.paymentMethod,
    required this.pickup,
    required this.destination,
    required this.idempotencyKey,
  });

  final String estimateId;
  final RideCategory category;
  final PaymentMethod paymentMethod;
  final Place pickup;
  final Place destination;

  final String idempotencyKey;

  @override
  List<Object?> get props =>
      [estimateId, category, paymentMethod, pickup, destination, idempotencyKey];
}

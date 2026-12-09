import 'package:equatable/equatable.dart';

import 'driver.dart';
import 'money.dart';
import 'ride.dart';
import 'ride_status.dart';

sealed class RideEvent extends Equatable {
  const RideEvent({
    required this.rideId,
    required this.version,
    required this.occurredAt,
  });

  final String rideId;
  final int version;
  final DateTime occurredAt;

  @override
  List<Object?> get props => [runtimeType, rideId, version, occurredAt];
}

final class RideSnapshotEvent extends RideEvent {
  const RideSnapshotEvent({
    required this.ride,
    required super.occurredAt,
  }) : super(rideId: '', version: 0);

  final Ride ride;

  @override
  String get rideId => ride.id;

  @override
  int get version => ride.version;

  @override
  List<Object?> get props => [...super.props, ride];
}

final class RideStatusChangedEvent extends RideEvent {
  const RideStatusChangedEvent({
    required super.rideId,
    required super.version,
    required super.occurredAt,
    required this.status,
    this.eta,
  });

  final RideStatus status;
  final Duration? eta;

  @override
  List<Object?> get props => [...super.props, status, eta];
}

final class DriverAssignedEvent extends RideEvent {
  const DriverAssignedEvent({
    required super.rideId,
    required super.version,
    required super.occurredAt,
    required this.driver,
    required this.location,
    this.eta,
  });

  final Driver driver;
  final DriverLocation location;
  final Duration? eta;

  @override
  List<Object?> get props => [...super.props, driver, location, eta];
}

final class DriverLocationUpdatedEvent extends RideEvent {
  const DriverLocationUpdatedEvent({
    required super.rideId,
    required super.version,
    required super.occurredAt,
    required this.location,
    this.eta,
  });

  final DriverLocation location;
  final Duration? eta;

  @override
  List<Object?> get props => [...super.props, location, eta];
}

final class DriverCancelledEvent extends RideEvent {
  const DriverCancelledEvent({
    required super.rideId,
    required super.version,
    required super.occurredAt,
    required this.reason,
  });

  final String reason;

  @override
  List<Object?> get props => [...super.props, reason];
}

final class RideCompletedEvent extends RideEvent {
  const RideCompletedEvent({
    required super.rideId,
    required super.version,
    required super.occurredAt,
    required this.finalFare,
  });

  final FareBreakdown finalFare;

  @override
  List<Object?> get props => [...super.props, finalFare];
}

final class RideCancelledEvent extends RideEvent {
  const RideCancelledEvent({
    required super.rideId,
    required super.version,
    required super.occurredAt,
    required this.cancellation,
    this.finalFare,
  });

  final RideCancellation cancellation;
  final FareBreakdown? finalFare;

  @override
  List<Object?> get props => [...super.props, cancellation, finalFare];
}

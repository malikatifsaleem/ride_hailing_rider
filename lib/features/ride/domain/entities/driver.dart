import 'package:equatable/equatable.dart';

import '../../../../core/geo/geo_point.dart';
import 'fare_estimate.dart';

class Vehicle extends Equatable {
  const Vehicle({
    required this.make,
    required this.model,
    required this.color,
    required this.plate,
  });

  final String make;
  final String model;
  final String color;
  final String plate;

  String get description => '$color $make $model';

  @override
  List<Object?> get props => [make, model, color, plate];
}

class Driver extends Equatable {
  const Driver({
    required this.id,
    required this.name,
    required this.rating,
    required this.phone,
    required this.vehicle,
    this.photoUrl,
  });

  final String id;
  final String name;
  final double rating;
  final String phone;
  final Vehicle vehicle;
  final String? photoUrl;

  @override
  List<Object?> get props => [id, name, rating, phone, vehicle, photoUrl];
}

class DriverLocation extends Equatable {
  const DriverLocation({required this.point, this.heading = 0});

  final GeoPoint point;
  final double heading;

  @override
  List<Object?> get props => [point, heading];
}

class NearbyDriver extends Equatable {
  const NearbyDriver({
    required this.id,
    required this.category,
    required this.location,
    required this.eta,
  });

  final String id;
  final RideCategory category;
  final DriverLocation location;
  final Duration eta;

  @override
  List<Object?> get props => [id, category, location, eta];
}

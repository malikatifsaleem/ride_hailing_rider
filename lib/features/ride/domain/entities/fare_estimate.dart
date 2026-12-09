import 'package:equatable/equatable.dart';

import '../../../../core/geo/geo_point.dart';
import 'money.dart';

enum RideCategory {
  economy('economy'),
  comfort('comfort'),
  xl('xl'),
  premium('premium');

  const RideCategory(this.wireName);

  final String wireName;

  static RideCategory? fromWire(String value) {
    for (final c in values) {
      if (c.wireName == value) return c;
    }
    return null;
  }
}

class RideOption extends Equatable {
  const RideOption({
    required this.category,
    required this.displayName,
    required this.description,
    required this.capacity,
    required this.fare,
    required this.available,
    required this.surgeMultiplier,
    required this.nearbyDrivers,
    this.pickupEta,
  });

  final RideCategory category;
  final String displayName;
  final String description;
  final int capacity;
  final FareRange fare;
  final bool available;
  final double surgeMultiplier;
  final int nearbyDrivers;

  final Duration? pickupEta;

  bool get hasSurge => surgeMultiplier > 1.0;

  @override
  List<Object?> get props => [
        category,
        displayName,
        description,
        capacity,
        fare,
        available,
        surgeMultiplier,
        nearbyDrivers,
        pickupEta,
      ];
}

class FareEstimate extends Equatable {
  const FareEstimate({
    required this.id,
    required this.expiresAt,
    required this.distanceMeters,
    required this.tripDuration,
    required this.route,
    required this.options,
  });

  final String id;
  final DateTime expiresAt;
  final int distanceMeters;
  final Duration tripDuration;
  final List<GeoPoint> route;
  final List<RideOption> options;

  bool isExpired(DateTime now) => !now.isBefore(expiresAt);

  RideOption? optionFor(RideCategory category) {
    for (final o in options) {
      if (o.category == category) return o;
    }
    return null;
  }

  List<RideOption> get availableOptions =>
      options.where((o) => o.available).toList(growable: false);

  FareEstimate copyWith({List<RideOption>? options}) => FareEstimate(
        id: id,
        expiresAt: expiresAt,
        distanceMeters: distanceMeters,
        tripDuration: tripDuration,
        route: route,
        options: options ?? this.options,
      );

  @override
  List<Object?> get props => [id, expiresAt, distanceMeters, tripDuration, route, options];
}

import 'fleet.dart';
import 'geo.dart';
import 'pricing.dart';
import 'scenario.dart';

abstract final class WireStatus {
  static const requested = 'requested';
  static const searching = 'searching';
  static const driverAssigned = 'driver_assigned';
  static const driverArriving = 'driver_arriving';
  static const driverArrived = 'driver_arrived';
  static const inProgress = 'in_progress';
  static const completed = 'completed';
  static const cancelled = 'cancelled';

  static const terminal = {completed, cancelled};
}

class ApiError implements Exception {
  const ApiError(this.status, this.code, this.message, {this.details});

  final int status;
  final String code;
  final String message;
  final Map<String, Object?>? details;

  Map<String, Object?> toJson() => {
        'error': {
          'code': code,
          'message': message,
          if (details != null) 'details': details,
        },
      };
}

class Session {
  Session({required this.userId, required this.expiresAt});
  final String userId;
  DateTime expiresAt;
}

class CategoryQuote {
  CategoryQuote({
    required this.spec,
    required this.range,
    required this.surge,
    required this.availableDrivers,
    required this.pickupEtaSeconds,
  });

  final CategorySpec spec;
  final FareRange range;
  final double surge;
  final int availableDrivers;
  final int? pickupEtaSeconds;

  bool get available => availableDrivers > 0;

  Map<String, Object?> toJson() => {
        'category': spec.code.name,
        'displayName': spec.displayName,
        'description': spec.description,
        'capacity': spec.capacity,
        'available': available,
        'nearbyDrivers': availableDrivers,
        'surgeMultiplier': surge,
        'pickupEtaSeconds': pickupEtaSeconds,
        'fare': {
          'minAmount': range.min,
          'maxAmount': range.max,
          'currency': FareCalculator.currency,
        },
      };
}

class EstimateRecord {
  EstimateRecord({
    required this.id,
    required this.riderId,
    required this.pickup,
    required this.destination,
    required this.route,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.quotes,
    required this.expiresAt,
  });

  final String id;
  final String riderId;
  final Coord pickup;
  final Coord destination;
  final List<Coord> route;
  final int distanceMeters;
  final int durationSeconds;
  final Map<CategoryCode, CategoryQuote> quotes;
  final DateTime expiresAt;

  Map<String, Object?> toJson() => {
        'estimateId': id,
        'expiresAt': expiresAt.toUtc().toIso8601String(),
        'distanceMeters': distanceMeters,
        'durationSeconds': durationSeconds,
        'currency': FareCalculator.currency,
        'route': route.map((c) => c.toJson()).toList(),
        'options': quotes.values.map((q) => q.toJson()).toList(),
      };
}

class RideRecord {
  RideRecord({
    required this.id,
    required this.riderId,
    required this.idempotencyKey,
    required this.quote,
    required this.paymentMethod,
    required this.pickup,
    required this.pickupName,
    required this.pickupAddress,
    required this.destination,
    required this.destinationName,
    required this.destinationAddress,
    required this.route,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.scenario,
    required this.speed,
  })  : createdAt = DateTime.now().toUtc(),
        updatedAt = DateTime.now().toUtc();

  final String id;
  final String riderId;
  final String idempotencyKey;
  final CategoryQuote quote;
  final String paymentMethod;
  final Coord pickup;
  final String pickupName;
  final String pickupAddress;
  final Coord destination;
  final String destinationName;
  final String destinationAddress;
  final List<Coord> route;
  final int distanceMeters;
  final int durationSeconds;
  final MockScenario scenario;
  final double speed;
  final DateTime createdAt;

  String status = WireStatus.requested;
  int version = 1;
  DateTime updatedAt;
  MockDriver? driver;
  Coord? driverLocation;
  double driverHeading = 0;
  int? etaSeconds;
  Map<String, Object?>? finalFare;
  Map<String, Object?>? cancellation;
  final Set<String> excludedDrivers = {};
  bool driverCancelledOnce = false;
  DateTime? realtimeStalledUntil;

  bool get isTerminal => WireStatus.terminal.contains(status);

  bool get realtimeStalled {
    final until = realtimeStalledUntil;
    return until != null && DateTime.now().isBefore(until);
  }

  void touch() {
    version++;
    updatedAt = DateTime.now().toUtc();
  }

  Map<String, Object?> get driverLocationJson => {
        'lat': driverLocation!.lat,
        'lng': driverLocation!.lng,
        'heading': driverHeading,
      };

  Map<String, Object?> toJson() => {
        'id': id,
        'status': status,
        'version': version,
        'category': quote.spec.code.name,
        'paymentMethod': paymentMethod,
        'pickup': {...pickup.toJson(), 'name': pickupName, 'address': pickupAddress},
        'destination': {
          ...destination.toJson(),
          'name': destinationName,
          'address': destinationAddress,
        },
        'route': route.map((c) => c.toJson()).toList(),
        'distanceMeters': distanceMeters,
        'durationSeconds': durationSeconds,
        'fareEstimate': {
          'minAmount': quote.range.min,
          'maxAmount': quote.range.max,
          'currency': FareCalculator.currency,
        },
        'driver': driver?.toJson(),
        'driverLocation': driverLocation == null ? null : driverLocationJson,
        'etaSeconds': etaSeconds,
        'finalFare': finalFare,
        'cancellation': cancellation,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };
}

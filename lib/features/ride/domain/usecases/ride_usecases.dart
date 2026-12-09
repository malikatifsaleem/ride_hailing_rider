import '../../../../core/error/failures.dart';
import '../../../../core/geo/geo_point.dart';
import '../../../../core/utils/result.dart';
import '../../../location/domain/entities/place.dart';
import '../entities/driver.dart';
import '../entities/fare_estimate.dart';
import '../entities/ride.dart';
import '../entities/ride_event.dart';
import '../entities/ride_status.dart';
import '../repositories/ride_repository.dart';

class GetFareEstimate {
  const GetFareEstimate(this._repository);

  final RideRepository _repository;

  static const minTripMeters = 200.0;

  Future<Result<FareEstimate>> call({
    required Place pickup,
    required Place destination,
  }) async {
    if (pickup.id == destination.id ||
        pickup.location.distanceTo(destination.location) < minTripMeters) {
      return const Err(ValidationFailure(
        'Pickup and destination are too close. Choose a different destination.',
        code: ErrorCodes.samePickupAndDestination,
      ));
    }
    final result = await _repository.estimateFare(
      pickup: pickup.location,
      destination: destination.location,
    );
    return result.map((estimate) {
      final sorted = [...estimate.options]..sort((a, b) {
          if (a.available != b.available) return a.available ? -1 : 1;
          return a.fare.min.compareTo(b.fare.min);
        });
      return estimate.copyWith(options: sorted);
    });
  }
}

class RequestRideParams {
  const RequestRideParams({
    required this.estimate,
    required this.category,
    required this.paymentMethod,
    required this.pickup,
    required this.destination,
    required this.idempotencyKey,
  });

  final FareEstimate estimate;
  final RideCategory category;
  final PaymentMethod paymentMethod;
  final Place pickup;
  final Place destination;
  final String idempotencyKey;
}

class RequestRide {
  const RequestRide(this._repository, {DateTime Function()? now}) : _now = now ?? DateTime.now;

  final RideRepository _repository;
  final DateTime Function() _now;

  Future<Result<Ride>> call(RequestRideParams params) async {
    if (params.estimate.isExpired(_now())) {
      return const Err(ValidationFailure(
        'Prices have changed since you last checked. Please review the updated fare.',
        code: ErrorCodes.estimateExpired,
      ));
    }
    final option = params.estimate.optionFor(params.category);
    if (option == null || !option.available) {
      return const Err(ValidationFailure(
        'This ride type is no longer available. Please choose another.',
        code: ErrorCodes.categoryUnavailable,
      ));
    }
    return _repository.requestRide(RideRequest(
      estimateId: params.estimate.id,
      category: params.category,
      paymentMethod: params.paymentMethod,
      pickup: params.pickup,
      destination: params.destination,
      idempotencyKey: params.idempotencyKey,
    ));
  }
}

class CancelRide {
  const CancelRide(this._repository);

  final RideRepository _repository;

  Future<Result<Ride>> call(Ride ride, {String? reason}) async {
    if (!ride.status.canCancel) {
      return Err(ConflictFailure(
        switch (ride.status) {
          RideStatus.completed => 'This ride has already been completed.',
          RideStatus.cancelled => 'This ride has already been cancelled.',
          _ => 'Your trip has started and can no longer be cancelled.',
        },
        code: ride.status == RideStatus.completed
            ? ErrorCodes.rideAlreadyCompleted
            : ErrorCodes.rideNotCancellable,
      ));
    }
    return _repository.cancelRide(ride.id, reason: reason);
  }
}

class GetRide {
  const GetRide(this._repository);
  final RideRepository _repository;

  Future<Result<Ride>> call(String rideId) => _repository.getRide(rideId);
}

class WatchRide {
  const WatchRide(this._repository);
  final RideRepository _repository;

  Stream<RideEvent> call(String rideId) => _repository.watchRide(rideId);
}

class GetNearbyDrivers {
  const GetNearbyDrivers(this._repository);
  final RideRepository _repository;

  Future<Result<List<NearbyDriver>>> call(GeoPoint around) => _repository.nearbyDrivers(around);
}

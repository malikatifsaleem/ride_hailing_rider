import '../entities/ride.dart';
import '../entities/ride_event.dart';
import '../entities/ride_status.dart';
import 'ride_state_machine.dart';

class ReduceOutcome {
  const ReduceOutcome._(this.ride, {required this.applied, this.needsResync = false, this.reason});

  factory ReduceOutcome.applied(Ride ride, {bool needsResync = false}) =>
      ReduceOutcome._(ride, applied: true, needsResync: needsResync);

  factory ReduceOutcome.ignored(Ride ride, String reason, {bool needsResync = false}) =>
      ReduceOutcome._(ride, applied: false, needsResync: needsResync, reason: reason);

  final Ride ride;
  final bool applied;

  final bool needsResync;

  final String? reason;
}

abstract final class RideEventReducer {
  static ReduceOutcome reduce(Ride current, RideEvent event) {
    if (event.rideId != current.id) {
      return ReduceOutcome.ignored(current, 'event for another ride');
    }
    if (event.version <= current.version) {
      return ReduceOutcome.ignored(current, 'stale or duplicate (v${event.version} <= v${current.version})');
    }

    final gap = event.version > current.version + 1;

    if (event is RideSnapshotEvent) {
      // Server snapshots are authoritative and already validated server-side.
      return ReduceOutcome.applied(event.ride);
    }

    if (current.status.isTerminal) {
      return ReduceOutcome.ignored(current, 'ride already ${current.status.name}');
    }

    ReduceOutcome transition(RideStatus to, Ride Function(Ride base) update) {
      if (to != current.status && !RideStateMachine.canTransition(current.status, to)) {
        return ReduceOutcome.ignored(
          current,
          'illegal transition ${current.status.name} → ${to.name}',
          needsResync: true,
        );
      }
      final base = current.copyWith(
        status: to,
        version: event.version,
        updatedAt: event.occurredAt,
      );
      return ReduceOutcome.applied(update(base), needsResync: gap);
    }

    return switch (event) {
      RideSnapshotEvent() => throw StateError('handled above'),
      DriverLocationUpdatedEvent(:final location, :final eta) => current.status.hasDriver
          ? ReduceOutcome.applied(
              current.copyWith(
                version: event.version,
                updatedAt: event.occurredAt,
                driverLocation: location,
                eta: eta,
              ),
              needsResync: gap,
            )
          : ReduceOutcome.ignored(current, 'location update without a driver', needsResync: true),
      RideStatusChangedEvent(:final status, :final eta) => transition(
          status,
          (base) => base.copyWith(
            eta: eta,
            // Returning to search means the previous driver is gone.
            driver: status == RideStatus.searching ? null : base.driver,
            driverLocation: status == RideStatus.searching ? null : base.driverLocation,
          ),
        ),
      DriverAssignedEvent(:final driver, :final location, :final eta) => transition(
          RideStatus.driverAssigned,
          (base) => base.copyWith(driver: driver, driverLocation: location, eta: eta),
        ),
      DriverCancelledEvent() => transition(
          RideStatus.searching,
          (base) => base.copyWith(driver: null, driverLocation: null, eta: null),
        ),
      RideCompletedEvent(:final finalFare) => transition(
          RideStatus.completed,
          (base) => base.copyWith(finalFare: finalFare, eta: null),
        ),
      RideCancelledEvent(:final cancellation, :final finalFare) => transition(
          RideStatus.cancelled,
          (base) => base.copyWith(cancellation: cancellation, finalFare: finalFare, eta: null),
        ),
    };
  }

  static Ride? reconcile(Ride? current, Ride fromServer) {
    if (current == null || current.id != fromServer.id) return fromServer;
    return fromServer.version >= current.version ? fromServer : null;
  }
}

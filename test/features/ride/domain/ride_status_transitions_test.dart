import 'package:flutter_test/flutter_test.dart';
import 'package:ride_hailing_rider/features/ride/domain/entities/ride.dart';
import 'package:ride_hailing_rider/features/ride/domain/entities/ride_event.dart';
import 'package:ride_hailing_rider/features/ride/domain/entities/ride_status.dart';
import 'package:ride_hailing_rider/features/ride/domain/logic/ride_event_reducer.dart';
import 'package:ride_hailing_rider/features/ride/domain/logic/ride_state_machine.dart';

import '../../../helpers/fixtures.dart';

void main() {
  group('RideStateMachine', () {
    test('allows the happy-path lifecycle', () {
      const path = [
        RideStatus.requested,
        RideStatus.searching,
        RideStatus.driverAssigned,
        RideStatus.driverArriving,
        RideStatus.driverArrived,
        RideStatus.inProgress,
        RideStatus.completed,
      ];
      for (var i = 1; i < path.length; i++) {
        expect(RideStateMachine.canTransition(path[i - 1], path[i]), isTrue,
            reason: '${path[i - 1]} → ${path[i]}');
      }
    });

    test('terminal states have no exits', () {
      for (final to in RideStatus.values) {
        expect(RideStateMachine.canTransition(RideStatus.completed, to), isFalse);
        expect(RideStateMachine.canTransition(RideStatus.cancelled, to), isFalse);
      }
    });

    test('a driver cancellation sends the ride back to searching', () {
      for (final from in [RideStatus.driverAssigned, RideStatus.driverArriving, RideStatus.driverArrived]) {
        expect(RideStateMachine.canTransition(from, RideStatus.searching), isTrue);
      }
      expect(RideStateMachine.canTransition(RideStatus.inProgress, RideStatus.searching), isFalse);
    });

    test('rejects impossible jumps', () {
      expect(RideStateMachine.canTransition(RideStatus.searching, RideStatus.completed), isFalse);
      expect(RideStateMachine.canTransition(RideStatus.requested, RideStatus.inProgress), isFalse);
      expect(RideStateMachine.canTransition(RideStatus.inProgress, RideStatus.driverArriving), isFalse);
    });

    test('rider cancellation is only possible before the trip starts', () {
      expect(RideStatus.values.where((s) => s.canCancel), [
        RideStatus.requested,
        RideStatus.searching,
        RideStatus.driverAssigned,
        RideStatus.driverArriving,
        RideStatus.driverArrived,
      ]);
    });

    test('every status maps to and from its wire name', () {
      for (final status in RideStatus.values) {
        expect(RideStatus.fromWire(status.wireName), status);
      }
      expect(RideStatus.fromWire('teleporting'), isNull);
    });
  });

  group('RideEventReducer', () {
    test('applies a full lifecycle of events in order', () {
      var current = ride();
      final events = <RideEvent>[
        statusEvent(RideStatus.searching, 2),
        assignedEvent(3),
        statusEvent(RideStatus.driverArriving, 4),
        locationEvent(5),
        statusEvent(RideStatus.driverArrived, 6),
        statusEvent(RideStatus.inProgress, 7),
        locationEvent(8),
        completedEvent(9),
      ];
      for (final event in events) {
        final outcome = RideEventReducer.reduce(current, event);
        expect(outcome.applied, isTrue, reason: outcome.reason);
        expect(outcome.needsResync, isFalse);
        current = outcome.ride;
      }
      expect(current.status, RideStatus.completed);
      expect(current.version, 9);
      expect(current.finalFare, finalFare);
      expect(current.driver, testDriver);
    });

    test('drops duplicate and out-of-order events', () {
      final current = ride(status: RideStatus.driverArriving, version: 5, driver: testDriver);

      final duplicate = RideEventReducer.reduce(current, statusEvent(RideStatus.driverArriving, 5));
      final stale = RideEventReducer.reduce(current, statusEvent(RideStatus.searching, 3));

      expect(duplicate.applied, isFalse);
      expect(stale.applied, isFalse);
      expect(stale.ride, same(current));
    });

    test('rejects illegal transitions and requests a resync', () {
      final current = ride(status: RideStatus.searching, version: 2);

      final outcome = RideEventReducer.reduce(current, statusEvent(RideStatus.completed, 3));

      expect(outcome.applied, isFalse);
      expect(outcome.needsResync, isTrue);
      expect(outcome.ride.status, RideStatus.searching);
    });

    test('detects a version gap: applies the event and requests a resync', () {
      final current = ride(status: RideStatus.driverArriving, version: 4, driver: testDriver);

      final outcome = RideEventReducer.reduce(current, statusEvent(RideStatus.driverArrived, 9));

      expect(outcome.applied, isTrue);
      expect(outcome.needsResync, isTrue);
      expect(outcome.ride.status, RideStatus.driverArrived);
    });

    test('driver cancellation clears the driver and returns to searching', () {
      final current = ride(
        status: RideStatus.driverArriving,
        version: 4,
        driver: testDriver,
        location: driverLocation,
        eta: const Duration(minutes: 3),
      );

      final outcome = RideEventReducer.reduce(current, driverCancelledEvent(5));

      expect(outcome.ride.status, RideStatus.searching);
      expect(outcome.ride.driver, isNull);
      expect(outcome.ride.driverLocation, isNull);
      expect(outcome.ride.eta, isNull);
    });

    test('a completed ride cannot be changed by late events', () {
      final current = ride(status: RideStatus.completed, version: 9, fare: finalFare);

      final outcome = RideEventReducer.reduce(current, locationEvent(10));

      expect(outcome.applied, isFalse);
      expect(outcome.ride.status, RideStatus.completed);
    });

    test('location updates move the driver and update the ETA', () {
      final current = ride(status: RideStatus.inProgress, version: 7, driver: testDriver, location: driverLocation);

      final outcome = RideEventReducer.reduce(current, locationEvent(8, lat: 25.15, eta: const Duration(minutes: 9)));

      expect(outcome.ride.driverLocation!.point.lat, 25.15);
      expect(outcome.ride.eta, const Duration(minutes: 9));
      expect(outcome.ride.status, RideStatus.inProgress);
    });

    test('location updates without a driver are ignored and trigger a resync', () {
      final outcome = RideEventReducer.reduce(ride(status: RideStatus.searching, version: 2), locationEvent(3));

      expect(outcome.applied, isFalse);
      expect(outcome.needsResync, isTrue);
    });

    test('snapshots are authoritative when newer', () {
      final current = ride(status: RideStatus.searching, version: 2);
      final snapshot = RideSnapshotEvent(
        ride: ride(status: RideStatus.inProgress, version: 12, driver: testDriver),
        occurredAt: DateTime.utc(2026),
      );

      final outcome = RideEventReducer.reduce(current, snapshot);

      expect(outcome.applied, isTrue);
      expect(outcome.ride.status, RideStatus.inProgress);
    });

    test('ignores events for another ride', () {
      final outcome = RideEventReducer.reduce(ride(), statusEvent(RideStatus.searching, 2, rideId: 'other'));
      expect(outcome.applied, isFalse);
    });

    test('reconcile never rolls state back to an older REST response', () {
      final current = ride(status: RideStatus.inProgress, version: 10);
      final older = ride(status: RideStatus.driverArriving, version: 6);
      final newer = ride(status: RideStatus.completed, version: 11);

      expect(RideEventReducer.reconcile(current, older), isNull);
      expect(RideEventReducer.reconcile(current, newer), newer);
      expect(RideEventReducer.reconcile(null, older), older);
    });
  });

  test('Ride.copyWith can explicitly clear nullable fields', () {
    final withDriver = ride(driver: testDriver, eta: const Duration(minutes: 1));
    final cleared = withDriver.copyWith(driver: null, eta: null);
    final untouched = withDriver.copyWith(status: RideStatus.searching);

    expect(cleared.driver, isNull);
    expect(cleared.eta, isNull);
    expect(untouched.driver, testDriver);
    expect(untouched.paymentMethod, PaymentMethod.cash);
  });
}

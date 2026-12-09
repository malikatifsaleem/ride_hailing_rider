import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:ride_hailing_rider/core/error/failures.dart';
import 'package:ride_hailing_rider/core/utils/result.dart';
import 'package:ride_hailing_rider/features/ride/domain/entities/fare_estimate.dart';
import 'package:ride_hailing_rider/features/ride/domain/entities/ride.dart';
import 'package:ride_hailing_rider/features/ride/domain/entities/ride_status.dart';
import 'package:ride_hailing_rider/features/ride/presentation/controllers/active_ride_controller.dart';
import 'package:ride_hailing_rider/features/ride/presentation/controllers/active_ride_state.dart';

import '../../../helpers/fakes.dart';
import '../../../helpers/fixtures.dart';

void main() {
  late RepositoryHarness harness;
  late ProviderContainer container;

  ActiveRideController controller() => container.read(activeRideControllerProvider.notifier);
  ActiveRideState state() => container.read(activeRideControllerProvider);

  Future<void> book({FareEstimate? quote, PaymentMethod payment = PaymentMethod.cash}) => controller().requestRide(
        estimate: quote ?? estimate(),
        category: RideCategory.economy,
        paymentMethod: payment,
        pickup: pickupPlace,
        destination: destinationPlace,
      );

  void stubCreate(Future<Result<Ride>> Function() answer) =>
      when(() => harness.repository.requestRide(any())).thenAnswer((_) => answer());

  List<RideRequest> capturedRequests() =>
      verify(() => harness.repository.requestRide(captureAny())).captured.cast<RideRequest>();

  setUp(() {
    harness = RepositoryHarness();
    container = harness.container();
    // Keep the notifier alive for the whole test.
    container.listen(activeRideControllerProvider, (_, _) {});
  });

  group('booking', () {
    test('creates the ride, persists it and subscribes to realtime events', () async {
      stubCreate(() async => Ok(ride()));

      await book();

      expect(state().ride?.id, 'ride_1');
      expect(state().isBooking, isFalse);
      verify(() => harness.repository.saveActiveRideId('ride_1')).called(1);
      verify(() => harness.repository.watchRide('ride_1')).called(1);
    });

    test('ignores repeated taps while a booking is in flight', () async {
      final response = Completer<Result<Ride>>();
      stubCreate(() => response.future);

      final first = book();
      final second = book();
      final third = book();
      expect(state().isBooking, isTrue);

      response.complete(Ok(ride()));
      await Future.wait([first, second, third]);

      verify(() => harness.repository.requestRide(any())).called(1);
    });

    test('ignores booking requests while a ride is already active', () async {
      stubCreate(() async => Ok(ride()));
      await book();
      await book();

      verify(() => harness.repository.requestRide(any())).called(1);
    });

    test('retry after a network failure reuses the same idempotency key', () async {
      stubCreate(() async => const Err(NetworkFailure()));
      await book();
      expect(state().bookingFailure, isA<NetworkFailure>());

      stubCreate(() async => Ok(ride()));
      await book();

      final requests = capturedRequests();
      expect(requests, hasLength(2));
      expect(requests[0].idempotencyKey, requests[1].idempotencyKey);
      expect(state().ride, isNotNull);
      expect(state().bookingFailure, isNull);
    });

    test('a different booking (new quote or payment method) gets a new key', () async {
      stubCreate(() async => const Err(TimeoutFailure()));
      await book();
      await book(payment: PaymentMethod.card);

      final requests = capturedRequests();
      expect(requests[0].idempotencyKey, isNot(requests[1].idempotencyKey));
    });

    test('an expired estimate is rejected before calling the API', () async {
      await book(quote: estimate(expiresAt: DateTime.now().subtract(const Duration(seconds: 1))));

      expect(state().bookingFailure?.code, ErrorCodes.estimateExpired);
      verifyNever(() => harness.repository.requestRide(any()));
    });

    test('"active ride exists" conflict restores the existing ride instead of failing', () async {
      stubCreate(() async => const Err(ConflictFailure(
            'You already have an active ride',
            code: ErrorCodes.activeRideExists,
            details: {'rideId': 'ride_existing'},
          )));
      when(() => harness.repository.getRide('ride_existing'))
          .thenAnswer((_) async => Ok(ride(id: 'ride_existing', status: RideStatus.searching, version: 2)));

      await book();

      expect(state().ride?.id, 'ride_existing');
      expect(state().bookingFailure, isNull);
      expect(state().notice?.message, contains('already have an active ride'));
    });
  });

  group('realtime updates', () {
    setUp(() async {
      stubCreate(() async => Ok(ride()));
      await book();
    });

    test('drives the ride through its lifecycle', () {
      harness.events
        ..add(statusEvent(RideStatus.searching, 2))
        ..add(assignedEvent(3));
      expect(state().ride?.status, RideStatus.driverAssigned);
      expect(state().ride?.driver, testDriver);

      harness.events
        ..add(statusEvent(RideStatus.driverArriving, 4))
        ..add(statusEvent(RideStatus.driverArrived, 5))
        ..add(statusEvent(RideStatus.inProgress, 6))
        ..add(completedEvent(7));

      expect(state().ride?.status, RideStatus.completed);
      expect(state().ride?.finalFare?.total, finalFare.total);
      verify(() => harness.repository.clearActiveRideId()).called(1);
    });

    test('driver cancelling after accepting returns to searching and notifies', () {
      harness.events
        ..add(statusEvent(RideStatus.searching, 2))
        ..add(assignedEvent(3))
        ..add(driverCancelledEvent(4));

      expect(state().ride?.status, RideStatus.searching);
      expect(state().ride?.driver, isNull);
      expect(state().notice?.severity, NoticeSeverity.warning);
    });

    test('duplicate events are harmless', () {
      harness.events
        ..add(statusEvent(RideStatus.searching, 2))
        ..add(assignedEvent(3))
        ..add(assignedEvent(3))
        ..add(statusEvent(RideStatus.searching, 2));

      expect(state().ride?.status, RideStatus.driverAssigned);
      expect(state().ride?.version, 3);
    });

    test('an illegal transition is rejected and triggers a REST resync', () async {
      when(() => harness.repository.getRide('ride_1'))
          .thenAnswer((_) async => Ok(ride(status: RideStatus.searching, version: 3)));

      harness.events.add(statusEvent(RideStatus.completed, 2));
      await pumpEventQueue();

      verify(() => harness.repository.getRide('ride_1')).called(1);
      expect(state().ride?.status, RideStatus.searching);
    });
  });

  group('cancellation', () {
    test('cancels a searching ride', () async {
      stubCreate(() async => Ok(ride(status: RideStatus.searching, version: 2)));
      await book();
      when(() => harness.repository.cancelRide('ride_1', reason: any(named: 'reason'))).thenAnswer(
        (_) async => Ok(ride(status: RideStatus.cancelled, version: 3)),
      );

      await controller().cancelRide();

      expect(state().ride?.status, RideStatus.cancelled);
      expect(state().isCancelling, isFalse);
    });

    test('refuses to cancel a completed ride without calling the API', () async {
      stubCreate(() async => Ok(ride(status: RideStatus.searching, version: 2)));
      await book();
      harness.events
        ..add(assignedEvent(3))
        ..add(statusEvent(RideStatus.driverArrived, 4))
        ..add(statusEvent(RideStatus.inProgress, 5))
        ..add(completedEvent(6));

      await controller().cancelRide();

      verifyNever(() => harness.repository.cancelRide(any(), reason: any(named: 'reason')));
      expect(state().ride?.status, RideStatus.completed);
      expect(state().notice?.message, 'This ride has already been completed.');
    });

    test('server conflict (completed meanwhile) resyncs to the true state', () async {
      stubCreate(() async => Ok(ride(status: RideStatus.driverArrived, version: 5, driver: testDriver)));
      await book();
      when(() => harness.repository.cancelRide('ride_1', reason: any(named: 'reason'))).thenAnswer(
        (_) async => const Err(ConflictFailure(
          'This ride has already been completed',
          code: ErrorCodes.rideAlreadyCompleted,
        )),
      );
      when(() => harness.repository.getRide('ride_1'))
          .thenAnswer((_) async => Ok(ride(status: RideStatus.completed, version: 9, fare: finalFare)));

      await controller().cancelRide();

      expect(state().ride?.status, RideStatus.completed);
      expect(state().notice?.message, 'This ride has already been completed');
    });
  });

  group('reliability', () {
    test('flags stale driver location, reconnects and polls over REST', () {
      fakeAsync((async) {
        stubCreate(() async => Ok(ride(status: RideStatus.searching, version: 2)));
        when(() => harness.repository.getRide('ride_1')).thenAnswer(
          (_) async => Ok(ride(status: RideStatus.driverArriving, version: 4, driver: testDriver)),
        );
        book();
        async.flushMicrotasks();
        harness.events
          ..add(assignedEvent(3))
          ..add(statusEvent(RideStatus.driverArriving, 4));

        async.elapse(const Duration(seconds: 3));
        expect(state().isLocationStale, isFalse);

        async.elapse(const Duration(seconds: 5)); // > 6s without location updates
        expect(state().isLocationStale, isTrue);
        verify(() => harness.repository.reconnectRealtime(force: true)).called(1);

        async.elapse(const Duration(seconds: 7));
        verify(() => harness.repository.getRide('ride_1')).called(greaterThanOrEqualTo(2));

        harness.events.add(locationEvent(5));
        async.elapse(const Duration(seconds: 1));
        expect(state().isLocationStale, isFalse);
      });
    });

    test('resyncs when the app returns to the foreground', () async {
      stubCreate(() async => Ok(ride(status: RideStatus.searching, version: 2)));
      await book();
      when(() => harness.repository.getRide('ride_1'))
          .thenAnswer((_) async => Ok(ride(status: RideStatus.driverAssigned, version: 3, driver: testDriver)));

      harness.lifecycle.emit(AppLifecycleState.resumed);
      await pumpEventQueue();

      verify(() => harness.repository.getRide('ride_1')).called(1);
      verify(() => harness.repository.reconnectRealtime()).called(1);
      expect(state().ride?.status, RideStatus.driverAssigned);
    });

    test('resyncs when connectivity comes back', () async {
      stubCreate(() async => Ok(ride(status: RideStatus.searching, version: 2)));
      await book();
      when(() => harness.repository.getRide('ride_1'))
          .thenAnswer((_) async => Ok(ride(status: RideStatus.searching, version: 2)));

      harness.connectivity.add(false);
      await pumpEventQueue();
      harness.connectivity.add(true);
      await pumpEventQueue();

      verify(() => harness.repository.getRide('ride_1')).called(1);
    });

    test('an unexpected API response keeps the last known state and warns', () async {
      stubCreate(() async => Ok(ride(status: RideStatus.searching, version: 2)));
      await book();
      when(() => harness.repository.getRide('ride_1'))
          .thenAnswer((_) async => const Err(UnexpectedResponseFailure()));

      await controller().resync();

      expect(state().ride?.status, RideStatus.searching);
      expect(state().notice?.severity, NoticeSeverity.warning);
    });

    test('restores an active ride after a restart', () async {
      when(() => harness.repository.getRide('ride_9'))
          .thenAnswer((_) async => Ok(ride(id: 'ride_9', status: RideStatus.inProgress, version: 20, driver: testDriver)));

      final failure = await controller().restore('ride_9');

      expect(failure, isNull);
      expect(state().ride?.status, RideStatus.inProgress);
      verify(() => harness.repository.watchRide('ride_9')).called(1);
    });

    test('does not restore a ride that was cancelled while the app was closed', () async {
      when(() => harness.repository.getRide('ride_9'))
          .thenAnswer((_) async => Ok(ride(id: 'ride_9', status: RideStatus.cancelled, version: 4)));

      await controller().restore('ride_9');

      expect(state().ride, isNull);
      verify(() => harness.repository.clearActiveRideId()).called(1);
    });
  });
}

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/di/core_providers.dart';
import '../../../../core/error/failures.dart';
import '../../../../core/utils/result.dart';
import '../../../location/domain/entities/place.dart';
import '../../domain/entities/fare_estimate.dart';
import '../../domain/entities/ride.dart';
import '../../domain/entities/ride_event.dart';
import '../../domain/entities/ride_status.dart';
import '../../domain/logic/ride_event_reducer.dart';
import '../../domain/usecases/ride_usecases.dart';
import '../../ride_providers.dart';
import 'active_ride_state.dart';

final activeRideControllerProvider =
    NotifierProvider<ActiveRideController, ActiveRideState>(ActiveRideController.new);

class ActiveRideController extends Notifier<ActiveRideState> {
  StreamSubscription<RideEvent>? _events;
  Timer? _watchdog;
  Timer? _poller;
  String? _pendingIdempotencyKey;
  String? _pendingSignature;
  Future<void>? _resyncInFlight;
  int _noticeSeq = 0;

  static const _uuid = Uuid();
  static const _pollInterval = Duration(seconds: 3);
  static const _watchdogInterval = Duration(seconds: 1);

  @override
  ActiveRideState build() {
    final lifecycle = ref.read(appLifecycleServiceProvider).changes.listen(_onLifecycle);
    final realtimeStatus = ref.read(rideRepositoryProvider).realtimeStatus.listen(
          (status) => state = state.copyWith(connection: status),
        );
    ref.listen(connectivityStatusProvider, (previous, next) {
      if (previous?.value == false && next.value == true) unawaited(resync());
    });
    ref.onDispose(() {
      lifecycle.cancel();
      realtimeStatus.cancel();
      _stopTracking();
    });
    return const ActiveRideState();
  }

  // ---------------------------------------------------------------------------
  // Booking
  // ---------------------------------------------------------------------------

  Future<void> requestRide({
    required FareEstimate estimate,
    required RideCategory category,
    required PaymentMethod paymentMethod,
    required Place pickup,
    required Place destination,
  }) async {
    if (state.isBooking || state.hasActiveRide) return;

    final signature = '${estimate.id}|${category.wireName}|${paymentMethod.wireName}';
    if (_pendingSignature != signature) {
      _pendingSignature = signature;
      _pendingIdempotencyKey = _uuid.v4();
    }

    state = state.copyWith(isBooking: true, bookingFailure: null);
    final result = await ref.read(requestRideProvider)(RequestRideParams(
      estimate: estimate,
      category: category,
      paymentMethod: paymentMethod,
      pickup: pickup,
      destination: destination,
      idempotencyKey: _pendingIdempotencyKey!,
    ));
    if (!ref.mounted) return;

    switch (result) {
      case Ok(:final value):
        _pendingSignature = null;
        _pendingIdempotencyKey = null;
        state = state.copyWith(isBooking: false);
        await _attach(value);
      case Err(failure: ConflictFailure(code: ErrorCodes.activeRideExists, :final details)):
        state = state.copyWith(isBooking: false);
        final rideId = details['rideId'];
        if (rideId is String) {
          await restore(rideId);
          _notify('You already have an active ride.', NoticeSeverity.info);
        }
      case Err(:final failure):
        // Keep the idempotency key: "Try again" must reuse it.
        state = state.copyWith(isBooking: false, bookingFailure: failure);
    }
  }

  void clearBookingFailure() => state = state.copyWith(bookingFailure: null);

  // ---------------------------------------------------------------------------
  // Cancellation
  // ---------------------------------------------------------------------------

  Future<void> cancelRide({String? reason}) async {
    final ride = state.ride;
    if (ride == null || state.isCancelling) return;

    state = state.copyWith(isCancelling: true);
    final result = await ref.read(cancelRideProvider)(ride, reason: reason);
    if (!ref.mounted) return;
    state = state.copyWith(isCancelling: false);

    switch (result) {
      case Ok(:final value):
        _applyAuthoritative(value);
      case Err(failure: final ConflictFailure failure):
        // e.g. the trip completed or started while the user tapped cancel.
        _notify(failure.message, NoticeSeverity.warning);
        await resync();
      case Err(:final failure):
        _notify(failure.message, NoticeSeverity.error);
    }
  }

  // ---------------------------------------------------------------------------
  // Recovery
  // ---------------------------------------------------------------------------

  Future<Failure?> restore(String rideId) async {
    final result = await ref.read(getRideProvider)(rideId);
    if (!ref.mounted) return null;
    switch (result) {
      case Ok(:final value):
        if (value.status == RideStatus.cancelled) {
          await ref.read(rideRepositoryProvider).clearActiveRideId();
          return null;
        }
        await _attach(value);
        return null;
      case Err(failure: NotFoundFailure()):
        await ref.read(rideRepositoryProvider).clearActiveRideId();
        return null;
      case Err(:final failure):
        return failure;
    }
  }

  Future<void> resync() => _resyncInFlight ??= _doResync().whenComplete(() => _resyncInFlight = null);

  Future<void> _doResync() async {
    final ride = state.ride;
    if (ride == null || ride.status.isTerminal) return;
    final result = await ref.read(getRideProvider)(ride.id);
    if (!ref.mounted) return;
    switch (result) {
      case Ok(:final value):
        _applyAuthoritative(value);
      case Err(failure: UnexpectedResponseFailure(:final message)):
        _notify(message, NoticeSeverity.warning);
      case Err(failure: NotFoundFailure()):
        _notify('This ride is no longer available.', NoticeSeverity.error);
        await dismiss();
      case Err():
        break; // Transient (offline/timeout): keep last known state.
    }
  }

  Future<void> dismiss() async {
    _stopTracking();
    await ref.read(rideRepositoryProvider).clearActiveRideId();
    if (!ref.mounted) return;
    state = ActiveRideState(connection: state.connection);
  }

  // ---------------------------------------------------------------------------
  // Internals
  // ---------------------------------------------------------------------------

  Future<void> _attach(Ride ride) async {
    _stopTracking();
    state = state.copyWith(
      ride: ride,
      isLocationStale: false,
      lastLocationAt: clock.now(),
      bookingFailure: null,
    );
    final repository = ref.read(rideRepositoryProvider);
    if (ride.status.isTerminal) {
      await repository.clearActiveRideId();
      return;
    }
    await repository.saveActiveRideId(ride.id);
    if (!ref.mounted) return;
    _events = ref.read(watchRideProvider)(ride.id).listen(
          _onEvent,
          onError: (Object e) => debugPrint('[ride] realtime error: $e'),
        );
    _watchdog = Timer.periodic(_watchdogInterval, (_) => _checkStaleness());
  }

  void _onEvent(RideEvent event) {
    final current = state.ride;
    if (current == null) return;
    final outcome = RideEventReducer.reduce(current, event);
    if (outcome.applied) {
      final statusChanged = outcome.ride.status != current.status;
      // Snapshots (sent on every resubscribe) deliberately don't count as
      // live updates, otherwise a stalled stream would look healthy after
      // each forced reconnect.
      final freshLocation =
          event is DriverLocationUpdatedEvent || event is DriverAssignedEvent || statusChanged;
      state = state.copyWith(
        ride: outcome.ride,
        lastLocationAt: freshLocation ? clock.now() : state.lastLocationAt,
        isLocationStale: freshLocation ? false : state.isLocationStale,
      );
      if (event is DriverCancelledEvent) {
        _notify(event.reason, NoticeSeverity.warning);
      }
      _afterRideChanged(outcome.ride);
    } else {
      debugPrint('[ride] ignored ${event.runtimeType}: ${outcome.reason}');
    }
    if (outcome.needsResync) unawaited(resync());
  }

  void _applyAuthoritative(Ride fromServer) {
    final current = state.ride;
    if (current != null && current.id != fromServer.id) return;
    final merged = RideEventReducer.reconcile(current, fromServer);
    if (merged == null) return; // Older than what we have.
    state = state.copyWith(ride: merged);
    _afterRideChanged(merged);
  }

  void _afterRideChanged(Ride ride) {
    if (ride.status.isTerminal) {
      _stopTracking();
      state = state.copyWith(isLocationStale: false);
      unawaited(ref.read(rideRepositoryProvider).clearActiveRideId());
    }
  }

  void _checkStaleness() {
    final ride = state.ride;
    final last = state.lastLocationAt;
    if (ride == null || last == null) return;

    final threshold = ref.read(appConfigProvider).locationStaleAfter;
    final stale = ride.status.expectsLocationUpdates && clock.now().difference(last) > threshold;

    if (stale && !state.isLocationStale) {
      debugPrint('[ride] location updates stale; reconnecting and polling');
      state = state.copyWith(isLocationStale: true);
      unawaited(ref.read(rideRepositoryProvider).reconnectRealtime(force: true));
      _poller ??= Timer.periodic(_pollInterval, (_) => resync());
      unawaited(resync());
    } else if (!stale && state.isLocationStale) {
      state = state.copyWith(isLocationStale: false);
    }
    if (!stale) {
      _poller?.cancel();
      _poller = null;
    }
  }

  void _onLifecycle(AppLifecycleState lifecycle) {
    if (lifecycle != AppLifecycleState.resumed || !state.hasActiveRide) return;
    // Timers/sockets may have been suspended in the background: catch up.
    unawaited(ref.read(rideRepositoryProvider).reconnectRealtime());
    unawaited(resync());
  }

  void _notify(String message, NoticeSeverity severity) {
    state = state.copyWith(
      notice: RideNotice(id: ++_noticeSeq, message: message, severity: severity),
    );
  }

  void _stopTracking() {
    _events?.cancel();
    _events = null;
    _watchdog?.cancel();
    _watchdog = null;
    _poller?.cancel();
    _poller = null;
  }
}

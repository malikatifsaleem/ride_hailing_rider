import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/di/core_providers.dart';
import '../../../../core/error/failures.dart';
import '../../../../core/utils/result.dart';
import '../../../location/domain/entities/place.dart';
import '../../../location/location_providers.dart';
import '../../domain/entities/driver.dart';
import '../../domain/entities/fare_estimate.dart';
import '../../domain/entities/ride.dart';
import '../../ride_providers.dart';

class BookingDraft {
  const BookingDraft({
    this.pickup,
    this.destination,
    this.category,
    this.paymentMethod = PaymentMethod.cash,
  });

  final Place? pickup;
  final Place? destination;
  final RideCategory? category;
  final PaymentMethod paymentMethod;

  bool get hasRoute => pickup != null && destination != null;

  static const _unset = Object();

  BookingDraft copyWith({
    Object? pickup = _unset,
    Object? destination = _unset,
    Object? category = _unset,
    PaymentMethod? paymentMethod,
  }) =>
      BookingDraft(
        pickup: identical(pickup, _unset) ? this.pickup : pickup as Place?,
        destination: identical(destination, _unset) ? this.destination : destination as Place?,
        category: identical(category, _unset) ? this.category : category as RideCategory?,
        paymentMethod: paymentMethod ?? this.paymentMethod,
      );
}

class BookingDraftController extends Notifier<BookingDraft> {
  @override
  BookingDraft build() => const BookingDraft();

  void setPickup(Place place) {
    state = state.copyWith(pickup: place);
    unawaited(ref.read(placesRepositoryProvider).addRecent(place));
  }

  void setDestination(Place place) {
    state = state.copyWith(destination: place);
    unawaited(ref.read(placesRepositoryProvider).addRecent(place));
  }

  void swap() => state = state.copyWith(pickup: state.destination, destination: state.pickup);

  void selectCategory(RideCategory category) => state = state.copyWith(category: category);

  void setPaymentMethod(PaymentMethod method) => state = state.copyWith(paymentMethod: method);

  void resetTrip() => state = BookingDraft(pickup: state.pickup, paymentMethod: state.paymentMethod);
}

final bookingDraftProvider =
    NotifierProvider<BookingDraftController, BookingDraft>(BookingDraftController.new);

class FareEstimateController extends AsyncNotifier<FareEstimate> {
  @override
  Future<FareEstimate> build() async {
    final pickup = ref.watch(bookingDraftProvider.select((d) => d.pickup));
    final destination = ref.watch(bookingDraftProvider.select((d) => d.destination));
    if (pickup == null || destination == null) {
      throw const ValidationFailure('Choose a pickup and destination first.');
    }
    final result = await ref.read(getFareEstimateProvider)(pickup: pickup, destination: destination);
    return switch (result) {
      Ok(:final value) => value,
      Err(:final failure) => throw failure,
    };
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    try {
      await future;
    } catch (_) {
      // Surfaced through `state` as AsyncError.
    }
  }
}

final fareEstimateProvider =
    AsyncNotifierProvider.autoDispose<FareEstimateController, FareEstimate>(
  FareEstimateController.new,
);

final currentPlaceProvider = FutureProvider<Place>((ref) async {
  final result = await ref.watch(placesRepositoryProvider).currentLocation();
  return switch (result) {
    Ok(:final value) => value,
    Err(:final failure) => throw failure,
  };
});

class NearbyDriversController extends AsyncNotifier<List<NearbyDriver>> {
  @override
  Future<List<NearbyDriver>> build() async {
    final refresh = ref.watch(appConfigProvider).nearbyDriversRefresh;
    final timer = Timer(refresh, ref.invalidateSelf);
    ref.onDispose(timer.cancel);

    final pickup = ref.watch(bookingDraftProvider.select((d) => d.pickup));
    final Place around = pickup ?? await ref.watch(currentPlaceProvider.future);
    final result = await ref.read(getNearbyDriversProvider)(around.location);
    return switch (result) {
      Ok(:final value) => value,
      // Keep showing the last known drivers on transient errors.
      Err(:final failure) => state.value ?? (throw failure),
    };
  }
}

final nearbyDriversProvider =
    AsyncNotifierProvider.autoDispose<NearbyDriversController, List<NearbyDriver>>(
  NearbyDriversController.new,
);

final recentPlacesProvider = FutureProvider.autoDispose<List<Place>>(
  (ref) => ref.watch(placesRepositoryProvider).recentPlaces(),
);

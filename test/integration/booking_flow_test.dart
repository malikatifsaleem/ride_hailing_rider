// Runs the real ride lifecycle (at 20x speed) against the mock backend, so
// give each test headroom beyond the default 30s on slow/loaded CI machines.
@Timeout(Duration(seconds: 90))
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ride_hailing_rider/core/config/app_config.dart';
import 'package:ride_hailing_rider/core/di/core_providers.dart';
import 'package:ride_hailing_rider/core/mock/dev_settings.dart';
import 'package:ride_hailing_rider/core/storage/token_storage.dart';
import 'package:ride_hailing_rider/core/utils/result.dart';
import 'package:ride_hailing_rider/features/auth/auth_providers.dart';
import 'package:ride_hailing_rider/features/ride/domain/entities/fare_estimate.dart';
import 'package:ride_hailing_rider/features/ride/domain/entities/ride.dart';
import 'package:ride_hailing_rider/features/ride/domain/entities/ride_status.dart';
import 'package:ride_hailing_rider/features/ride/presentation/controllers/active_ride_controller.dart';
import 'package:ride_hailing_rider/features/ride/presentation/controllers/active_ride_state.dart';
import 'package:ride_hailing_rider/features/ride/ride_providers.dart';
import 'package:ride_mock_backend/ride_mock_backend.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fakes.dart';
import '../helpers/fixtures.dart';

const integrationConfig = AppConfig(
  environment: AppEnvironment.dev,
  apiBaseUrl: 'https://mock.local',
  wsUrl: 'wss://mock.local/ws',
  useMockBackend: true,
  enableDevTools: true, // sends the X-Mock-Scenario header
  enableHttpLogs: false,
);

void main() {
  late ProviderContainer container;
  late MockRideBackend backend;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    backend = MockRideBackend(defaultSpeed: 20);
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        appConfigProvider.overrideWithValue(integrationConfig),
        sharedPreferencesProvider.overrideWithValue(prefs),
        tokenStorageProvider.overrideWithValue(InMemoryTokenStorage()),
        mockBackendProvider.overrideWithValue(backend),
        notificationServiceProvider.overrideWithValue(FakeNotificationService()),
        appLifecycleServiceProvider.overrideWithValue(FakeLifecycleService()),
        connectivityStatusProvider.overrideWith((ref) => Stream.value(true)),
        accessTokenSourceProvider.overrideWith((ref) => ref.watch(authRepositoryImplProvider)),
      ],
    );
    container.listen(activeRideControllerProvider, (_, _) {});
    // The dev menu speed header wins over the backend default.
    container.read(devSettingsProvider.notifier).setSpeed(20);
    expect((await container.read(authRepositoryProvider).ensureSignedIn()).isOk, isTrue);
  });

  tearDown(() => backend.dispose());

  Future<FareEstimate> quote() async {
    final result = await container.read(getFareEstimateProvider)(pickup: pickupPlace, destination: destinationPlace);
    return result.valueOrNull!;
  }

  Future<void> book(FareEstimate estimate) => container.read(activeRideControllerProvider.notifier).requestRide(
        estimate: estimate,
        category: estimate.availableOptions.first.category,
        paymentMethod: PaymentMethod.card,
        pickup: pickupPlace,
        destination: destinationPlace,
      );

  Future<ActiveRideState> waitFor(bool Function(ActiveRideState s) predicate) {
    final completer = Completer<ActiveRideState>();
    final sub = container.listen(activeRideControllerProvider, (_, next) {
      if (predicate(next) && !completer.isCompleted) completer.complete(next);
    }, fireImmediately: true);
    return completer.future.timeout(const Duration(seconds: 60)).whenComplete(sub.close);
  }

  test('estimate → book → realtime lifecycle → completed with final fare', () async {
    final estimate = await quote();
    expect(estimate.options, isNotEmpty);
    expect(estimate.route, isNotEmpty);

    final seen = <RideStatus>{};
    container.listen(activeRideControllerProvider, (_, next) {
      final status = next.ride?.status;
      if (status != null) seen.add(status);
    });

    await book(estimate);
    final done = await waitFor((s) => s.ride?.status == RideStatus.completed);

    expect(seen, containsAll([
      RideStatus.searching,
      RideStatus.driverAssigned,
      RideStatus.driverArriving,
      RideStatus.driverArrived,
      RideStatus.inProgress,
      RideStatus.completed,
    ]));
    expect(done.ride!.finalFare!.total.minorUnits, greaterThan(0));
    expect(done.ride!.paymentMethod, PaymentMethod.card);
    expect(await container.read(rideRepositoryProvider).activeRideId(), isNull);
  });

  test('lost booking response: the idempotent retry returns the same ride', () async {
    container.read(devSettingsProvider.notifier).setScenario(MockScenario.lostResponse);
    final estimate = await quote();
    final request = RideRequest(
      estimateId: estimate.id,
      category: estimate.availableOptions.first.category,
      paymentMethod: PaymentMethod.cash,
      pickup: pickupPlace,
      destination: destinationPlace,
      idempotencyKey: 'lost-response-key-0001',
    );
    final repository = container.read(rideRepositoryProvider);

    // The server creates the ride but the response is dropped; the retry
    // interceptor replays the POST with the same key and gets the same ride.
    final first = await repository.requestRide(request);
    final second = await repository.requestRide(request);

    expect(first.valueOrNull?.id, isNotNull);
    expect(second.valueOrNull?.id, first.valueOrNull?.id);
  });

  test('booking twice through the controller never creates a second ride', () async {
    final estimate = await quote();
    await Future.wait([book(estimate), book(estimate), book(estimate)]);
    final rideId = container.read(activeRideControllerProvider).ride?.id;

    await book(estimate);

    expect(rideId, isNotNull);
    expect(container.read(activeRideControllerProvider).ride?.id, rideId);
    expect(container.read(activeRideControllerProvider).bookingFailure, isNull);
  });

  test('driver cancels after accepting → re-dispatched to a new driver', () async {
    container.read(devSettingsProvider.notifier).setScenario(MockScenario.driverCancels);
    await book(await quote());

    final firstDriver = (await waitFor((s) => s.ride?.driver != null)).ride!.driver!;
    final requeued = await waitFor((s) => s.ride?.status == RideStatus.searching && s.notice != null);
    expect(requeued.ride!.driver, isNull);

    final second = await waitFor((s) => s.ride?.driver != null);
    expect(second.ride!.driver!.id, isNot(firstDriver.id));
  });

  test('cancelling a completed ride is refused with a clear message', () async {
    await book(await quote());
    await waitFor((s) => s.ride?.status == RideStatus.completed);

    await container.read(activeRideControllerProvider.notifier).cancelRide();

    final state = container.read(activeRideControllerProvider);
    expect(state.ride!.status, RideStatus.completed);
    expect(state.notice!.message, 'This ride has already been completed.');
  });

  test('server rejects cancelling a completed ride with 409 (API contract)', () async {
    await book(await quote());
    final rideId = (await waitFor((s) => s.ride?.status == RideStatus.completed)).ride!.id;

    final result = await container.read(rideRepositoryProvider).cancelRide(rideId);

    expect(result, isA<Err<Ride>>());
    expect(result.failureOrNull!.code, 'RIDE_ALREADY_COMPLETED');
  });

  test('flaky network (503s) is absorbed by the retry policy', () async {
    container.read(devSettingsProvider.notifier).setScenario(MockScenario.flakyNetwork);
    final result = await container.read(getFareEstimateProvider)(pickup: pickupPlace, destination: destinationPlace);
    expect(result.isOk, isTrue);
  });

  test('malformed responses surface as UnexpectedResponseFailure', () async {
    container.read(devSettingsProvider.notifier).setScenario(MockScenario.malformedResponse);
    final result = await container.read(getFareEstimateProvider)(pickup: pickupPlace, destination: destinationPlace);
    expect(result.failureOrNull?.runtimeType.toString(), 'UnexpectedResponseFailure');
  });

  test('offline mode surfaces a network failure after bounded retries', () async {
    container.read(networkSimulatorProvider).offline = true;
    final result = await container.read(getFareEstimateProvider)(pickup: pickupPlace, destination: destinationPlace);
    expect(result.failureOrNull?.runtimeType.toString(), 'NetworkFailure');
  });

  test('expired access token is refreshed transparently', () async {
    backend.expireAccessTokens();
    final result = await container.read(getFareEstimateProvider)(pickup: pickupPlace, destination: destinationPlace);
    expect(result.isOk, isTrue);
  });
}

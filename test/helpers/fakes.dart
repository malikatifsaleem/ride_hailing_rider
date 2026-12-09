import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:mocktail/mocktail.dart';
import 'package:ride_hailing_rider/core/config/app_config.dart';
import 'package:ride_hailing_rider/core/di/core_providers.dart';
import 'package:ride_hailing_rider/core/geo/geo_point.dart';
import 'package:ride_hailing_rider/core/lifecycle/app_lifecycle_service.dart';
import 'package:ride_hailing_rider/core/notifications/notification_service.dart';
import 'package:ride_hailing_rider/core/realtime/realtime_connection_status.dart';
import 'package:ride_hailing_rider/features/ride/domain/entities/ride.dart';
import 'package:ride_hailing_rider/features/ride/domain/entities/ride_event.dart';
import 'package:ride_hailing_rider/features/ride/domain/repositories/ride_repository.dart';
import 'package:ride_hailing_rider/features/ride/ride_providers.dart';

import 'fixtures.dart';

class MockRideRepository extends Mock implements RideRepository {}

class FakeNotificationService implements NotificationService {
  final shown = <AppNotification>[];
  final cancelled = <int>[];
  final _taps = StreamController<String>.broadcast();

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<void> show(AppNotification notification) async => shown.add(notification);

  @override
  Future<void> cancel(int id) async => cancelled.add(id);

  @override
  Stream<String> get onTap => _taps.stream;
}

class FakeLifecycleService implements AppLifecycleService {
  final _controller = StreamController<AppLifecycleState>.broadcast(sync: true);

  void emit(AppLifecycleState state) => _controller.add(state);

  @override
  Stream<AppLifecycleState> get changes => _controller.stream;

  @override
  void dispose() => _controller.close();
}

const testConfig = AppConfig(
  environment: AppEnvironment.dev,
  apiBaseUrl: 'https://mock.local',
  wsUrl: 'wss://mock.local/ws',
  useMockBackend: true,
  enableDevTools: false,
  enableHttpLogs: false,
  locationStaleAfter: Duration(seconds: 6),
);

class RepositoryHarness {
  RepositoryHarness() {
    registerFallbackValue(_fallbackRequest);
    registerFallbackValue(const GeoPoint(0, 0));
    when(() => repository.realtimeStatus).thenAnswer((_) => const Stream.empty());
    when(() => repository.watchRide(any())).thenAnswer((_) => events.stream);
    when(() => repository.saveActiveRideId(any())).thenAnswer((_) async {});
    when(() => repository.clearActiveRideId()).thenAnswer((_) async {});
    when(() => repository.activeRideId()).thenAnswer((_) async => null);
    when(() => repository.reconnectRealtime(force: any(named: 'force'))).thenAnswer((_) async {});
  }

  final repository = MockRideRepository();
  final events = StreamController<RideEvent>.broadcast(sync: true);
  final lifecycle = FakeLifecycleService();
  final notifications = FakeNotificationService();
  final connectivity = StreamController<bool>.broadcast(sync: true);

  List<Override> get overrides => [
        appConfigProvider.overrideWithValue(testConfig),
        rideRepositoryProvider.overrideWithValue(repository),
        appLifecycleServiceProvider.overrideWithValue(lifecycle),
        notificationServiceProvider.overrideWithValue(notifications),
        connectivityStatusProvider.overrideWith((ref) => connectivity.stream),
      ];

  ProviderContainer container() => ProviderContainer.test(
        overrides: overrides,
        retry: (_, _) => null,
      );
}

final _fallbackRequest = RideRequest(
  estimateId: 'est',
  category: estimate().options.first.category,
  paymentMethod: PaymentMethod.cash,
  pickup: pickupPlace,
  destination: destinationPlace,
  idempotencyKey: 'fallback-key',
);

StreamController<RealtimeConnectionStatus> realtimeStatusController() =>
    StreamController<RealtimeConnectionStatus>.broadcast(sync: true);

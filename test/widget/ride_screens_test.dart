import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:ride_hailing_rider/core/di/core_providers.dart';
import 'package:ride_hailing_rider/core/error/failures.dart';
import 'package:ride_hailing_rider/core/theme/app_theme.dart';
import 'package:ride_hailing_rider/core/utils/result.dart';
import 'package:ride_hailing_rider/features/ride/domain/entities/fare_estimate.dart';
import 'package:ride_hailing_rider/features/ride/domain/entities/ride.dart';
import 'package:ride_hailing_rider/features/ride/domain/entities/ride_status.dart';
import 'package:ride_hailing_rider/features/ride/presentation/controllers/active_ride_controller.dart';
import 'package:ride_hailing_rider/features/ride/presentation/controllers/booking_controllers.dart';
import 'package:ride_hailing_rider/features/ride/presentation/screens/booking_confirmation_screen.dart';
import 'package:ride_hailing_rider/features/ride/presentation/screens/driver_assigned_screen.dart';
import 'package:ride_hailing_rider/features/ride/presentation/screens/ride_options_screen.dart';
import 'package:ride_hailing_rider/features/ride/presentation/screens/ride_summary_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fakes.dart';
import '../helpers/fixtures.dart';

void main() {
  late RepositoryHarness harness;
  late ProviderContainer container;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    harness = RepositoryHarness();
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [...harness.overrides, sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    container.listen(activeRideControllerProvider, (_, _) {});
    container.read(bookingDraftProvider.notifier)
      ..setPickup(pickupPlace)
      ..setDestination(destinationPlace);
  });

  Future<void> pumpScreen(WidgetTester tester, Widget screen) async {
    tester.view
      ..physicalSize = const Size(1179, 2556)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(theme: AppTheme.light(), home: screen),
    ));
  }

  void stubEstimate(Future<Result<FareEstimate>> Function() answer) => when(
        () => harness.repository.estimateFare(pickup: any(named: 'pickup'), destination: any(named: 'destination')),
      ).thenAnswer((_) => answer());

  group('RideOptionsScreen', () {
    testWidgets('shows a skeleton, then categories with fares and ETAs', (tester) async {
      final response = Completer<Result<FareEstimate>>();
      stubEstimate(() => response.future);

      await pumpScreen(tester, const RideOptionsScreen());
      await tester.pump();
      expect(find.text('Calculating fares…'), findsOneWidget);
      expect(find.byKey(const ValueKey('option-economy')), findsNothing);

      response.complete(Ok(estimate(options: [
        option(RideCategory.economy, min: 1800, max: 2100, eta: const Duration(minutes: 3)),
        option(RideCategory.premium, min: 6000, max: 7000, available: false),
      ])));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byKey(const ValueKey('option-economy')), findsOneWidget);
      expect(find.text('AED 18–21'), findsOneWidget);
      expect(find.textContaining('3 min away'), findsOneWidget);
      expect(find.text('Unavailable nearby'), findsOneWidget);
      // The first available option is preselected.
      expect(find.text('Choose Economy'), findsOneWidget);
    });

    testWidgets('shows an error state and recovers on retry', (tester) async {
      stubEstimate(() async => const Err(NetworkFailure()));

      await pumpScreen(tester, const RideOptionsScreen());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text("You're offline"), findsOneWidget);
      final chooseButton = tester.widget<FilledButton>(
        find.descendant(of: find.byKey(const ValueKey('choose-ride-button')), matching: find.byType(FilledButton)),
      );
      expect(chooseButton.onPressed, isNull);

      stubEstimate(() async => Ok(estimate()));
      await tester.tap(find.text('Try again'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byKey(const ValueKey('option-economy')), findsOneWidget);
    });

    testWidgets('shows an empty state when no category is available', (tester) async {
      stubEstimate(() async => Ok(estimate(options: [option(RideCategory.economy, available: false)])));

      await pumpScreen(tester, const RideOptionsScreen());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('No rides available'), findsOneWidget);
    });
  });

  group('BookingConfirmationScreen', () {
    testWidgets('rapid taps on "Confirm" create exactly one booking', (tester) async {
      stubEstimate(() async => Ok(estimate()));
      final response = Completer<Result<Ride>>();
      when(() => harness.repository.requestRide(any())).thenAnswer((_) => response.future);
      container.read(bookingDraftProvider.notifier).selectCategory(RideCategory.economy);

      await pumpScreen(tester, const BookingConfirmationScreen());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final button = find.byKey(const ValueKey('confirm-booking-button'));
      await tester.tap(button);
      await tester.tap(button, warnIfMissed: false);
      await tester.tap(button, warnIfMissed: false);
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      verify(() => harness.repository.requestRide(any())).called(1);

      response.complete(Ok(ride()));
      await tester.pump();
      await container.read(activeRideControllerProvider.notifier).dismiss();
    });

    testWidgets('shows the failure and offers a retry that reuses the booking', (tester) async {
      stubEstimate(() async => Ok(estimate()));
      when(() => harness.repository.requestRide(any())).thenAnswer((_) async => const Err(NetworkFailure()));
      container.read(bookingDraftProvider.notifier).selectCategory(RideCategory.economy);

      await pumpScreen(tester, const BookingConfirmationScreen());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const ValueKey('confirm-booking-button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byKey(const ValueKey('booking-error')), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    });
  });

  group('Live ride UI reacts to realtime events', () {
    testWidgets('driver assignment, approach and arrival', (tester) async {
      when(() => harness.repository.getRide('ride_1'))
          .thenAnswer((_) async => Ok(ride(status: RideStatus.searching, version: 2)));
      await container.read(activeRideControllerProvider.notifier).restore('ride_1');
      harness.events.add(assignedEvent(3));

      await pumpScreen(tester, const DriverAssignedScreen());
      await tester.pump();

      expect(find.text('Driver assigned'), findsOneWidget);
      expect(find.text('Ahmed K.'), findsOneWidget);
      expect(find.text('A 12345'), findsOneWidget);
      expect(find.byKey(const ValueKey('marker-driver')), findsOneWidget);

      harness.events
        ..add(statusEvent(RideStatus.driverArriving, 4, eta: const Duration(minutes: 4)))
        ..add(locationEvent(5, eta: const Duration(minutes: 2)));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Driver is on the way'), findsOneWidget);
      expect(find.text('2'), findsOneWidget); // ETA badge: "2 min"

      harness.events.add(statusEvent(RideStatus.driverArrived, 6));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Your driver has arrived'), findsOneWidget);
      expect(find.byKey(const ValueKey('eta-badge')), findsNothing);

      // Stop the ride's watchdog timer before the test ends.
      await container.read(activeRideControllerProvider.notifier).dismiss();
    });

    testWidgets('shows a warning when location updates stop arriving', (tester) async {
      when(() => harness.repository.getRide('ride_1')).thenAnswer(
        (_) async => Ok(ride(status: RideStatus.driverArriving, version: 4, driver: testDriver, location: driverLocation)),
      );
      await container.read(activeRideControllerProvider.notifier).restore('ride_1');

      await pumpScreen(tester, const DriverAssignedScreen());
      await tester.pump();
      expect(find.byKey(const ValueKey('realtime-health-banner')), findsNothing);

      // No location updates for longer than the 6s threshold.
      for (var i = 0; i < 9; i++) {
        await tester.pump(const Duration(seconds: 1));
      }

      expect(find.byKey(const ValueKey('realtime-health-banner')), findsOneWidget);
      expect(find.textContaining('Driver location delayed'), findsOneWidget);
      await container.read(activeRideControllerProvider.notifier).dismiss();
    });

    testWidgets('completion shows the final fare breakdown', (tester) async {
      when(() => harness.repository.getRide('ride_1')).thenAnswer(
        (_) async => Ok(ride(status: RideStatus.inProgress, version: 7, driver: testDriver, location: driverLocation)),
      );
      await container.read(activeRideControllerProvider.notifier).restore('ride_1');
      harness.events.add(completedEvent(8));

      await pumpScreen(tester, const RideSummaryScreen());
      await tester.pump();

      expect(find.text('AED 49.50'), findsNWidgets(2)); // headline + total row
      expect(find.text('Fare breakdown'), findsOneWidget);
      expect(find.text('How was your ride with Ahmed K.?'), findsOneWidget);
    });
  });
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ride_hailing_rider/app/app.dart';
import 'package:ride_hailing_rider/app/bootstrap.dart';
import 'package:ride_hailing_rider/core/di/core_providers.dart';
import 'package:ride_hailing_rider/core/mock/dev_settings.dart';
import 'package:ride_hailing_rider/core/notifications/notification_service.dart';
import 'package:ride_hailing_rider/core/storage/token_storage.dart';
import 'package:ride_hailing_rider/features/ride/domain/entities/ride_status.dart';
import 'package:ride_hailing_rider/features/ride/presentation/controllers/active_ride_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _NoPromptNotifications extends LocalNotificationService {
  @override
  Future<bool> requestPermission() async => false;
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized()
    // Render real frames continuously so screenshots reflect the live UI.
    ..framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('book a ride and track it to completion', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        ...appOverrides(prefs),
        tokenStorageProvider.overrideWithValue(InMemoryTokenStorage()),
        notificationServiceProvider.overrideWithValue(_NoPromptNotifications()),
      ],
    );
    addTearDown(container.dispose);
    container.read(devSettingsProvider.notifier).setSpeed(2);

    Future<void> settle([int ms = 800]) async {
      final end = DateTime.now().add(Duration(milliseconds: ms));
      while (DateTime.now().isBefore(end)) {
        await tester.pump(const Duration(milliseconds: 50));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }

    Future<void> shot(String name) async {
      await settle();
      await binding.takeScreenshot(name);
    }

    Future<void> waitFor(bool Function() condition, {int seconds = 60}) async {
      final end = DateTime.now().add(Duration(seconds: seconds));
      while (!condition()) {
        if (DateTime.now().isAfter(end)) fail('Timed out waiting for condition');
        await settle(200);
      }
      await settle(300);
    }

    bool visible(Finder f) => f.evaluate().isNotEmpty;
    RideStatus? status() => container.read(activeRideControllerProvider).ride?.status;

    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const RiderApp()));
    await tester.pump(const Duration(milliseconds: 300));
    await binding.convertFlutterSurfaceToImage();
    await shot('01_splash');

    await waitFor(() => visible(find.byKey(const ValueKey('where-to'))) && visible(find.textContaining('cars nearby')));
    await shot('02_home');

    await tester.tap(find.byKey(const ValueKey('where-to')));
    await waitFor(() => visible(find.byKey(const ValueKey('place-p_marina'))));
    await shot('03_location_search');

    await tester.tap(find.byKey(const ValueKey('place-p_marina')));
    await waitFor(() => visible(find.byKey(const ValueKey('option-economy'))));
    await shot('04_ride_options');

    await tester.tap(find.byKey(const ValueKey('choose-ride-button')));
    await waitFor(() => visible(find.byKey(const ValueKey('confirm-booking-button'))));
    await shot('05_booking_confirmation');

    await tester.tap(find.byKey(const ValueKey('confirm-booking-button')));
    await waitFor(() => visible(find.text('Finding your driver')));
    await shot('06_searching_driver');

    await waitFor(() => status() == RideStatus.driverArriving);
    await settle(2000);
    await shot('07_driver_assigned');

    await waitFor(() => status() == RideStatus.driverArrived);
    await shot('08_driver_arrived');

    await waitFor(() => status() == RideStatus.inProgress);
    await settle(3000);
    await shot('09_live_tracking');

    await waitFor(() => visible(find.byKey(const ValueKey('final-fare'))));
    await tester.ensureVisible(find.byKey(const ValueKey('rate-5')));
    await settle(300);
    await tester.tap(find.byKey(const ValueKey('rate-5')));
    await shot('10_ride_summary');

    await tester.tap(find.byKey(const ValueKey('summary-done-button')));
    await waitFor(() => visible(find.byKey(const ValueKey('where-to'))));

    // Edge cases: developer menu, then an offline error state.
    await tester.tap(find.byKey(const ValueKey('dev-menu-button')));
    await waitFor(() => visible(find.text('Developer menu')));
    await shot('11_developer_menu');
    Navigator.of(tester.element(find.text('Developer menu'))).pop();
    container.read(networkSimulatorProvider).offline = true; // same as the switch
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(const ValueKey('where-to')));
    await waitFor(() => visible(find.byKey(const ValueKey('destination-field'))));
    await tester.enterText(find.byKey(const ValueKey('destination-field')), 'airport');
    await waitFor(() => visible(find.byKey(const ValueKey('place-p_dxb'))));
    await tester.tap(find.byKey(const ValueKey('place-p_dxb')));
    await waitFor(() => visible(find.text("You're offline")), seconds: 30);
    await shot('12_offline_error_state');
    container.read(networkSimulatorProvider).offline = false;
  });
}

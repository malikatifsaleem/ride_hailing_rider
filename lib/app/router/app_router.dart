import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/location/presentation/screens/location_search_screen.dart';
import '../../features/ride/presentation/controllers/active_ride_controller.dart';
import '../../features/ride/presentation/screens/booking_confirmation_screen.dart';
import '../../features/ride/presentation/screens/driver_assigned_screen.dart';
import '../../features/ride/presentation/screens/home_screen.dart';
import '../../features/ride/presentation/screens/ride_options_screen.dart';
import '../../features/ride/presentation/screens/ride_summary_screen.dart';
import '../../features/ride/presentation/screens/ride_tracking_screen.dart';
import '../../features/ride/presentation/screens/searching_driver_screen.dart';
import '../../features/splash/presentation/splash_screen.dart';
import 'app_routes.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

// go_router's automatic page type detection looks for the legacy
// `package:flutter/material` MaterialApp, so pages are built explicitly.
Page<void> _page(GoRouterState state, Widget child) =>
    MaterialPage<void>(key: state.pageKey, name: state.uri.path, child: child);

final appRouterProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: AppRoutes.splash,
    debugLogDiagnostics: false,
    redirect: (context, state) {
      // Ride screens are only reachable while there is a ride to show
      // (guards deep links and stale back-stack entries).
      final path = state.uri.path;
      if (AppRoutes.isRideRoute(path) && ref.read(activeRideControllerProvider).ride == null) {
        return AppRoutes.home;
      }
      return null;
    },
    routes: [
      GoRoute(path: AppRoutes.splash, pageBuilder: (_, s) => _page(s, const SplashScreen())),
      GoRoute(
        path: AppRoutes.home,
        pageBuilder: (_, s) => _page(s, const HomeScreen()),
        routes: [
          GoRoute(
            path: 'search',
            pageBuilder: (_, s) => _page(
              s,
              LocationSearchScreen(
                initialField: s.uri.queryParameters['field'] == LocationField.pickup.name
                    ? LocationField.pickup
                    : LocationField.destination,
              ),
            ),
          ),
          GoRoute(
            path: 'options',
            pageBuilder: (_, s) => _page(s, const RideOptionsScreen()),
            routes: [
              GoRoute(
                path: 'confirm',
                pageBuilder: (_, s) => _page(s, const BookingConfirmationScreen()),
              ),
            ],
          ),
        ],
      ),
      GoRoute(path: AppRoutes.searching, pageBuilder: (_, s) => _page(s, const SearchingDriverScreen())),
      GoRoute(path: AppRoutes.driver, pageBuilder: (_, s) => _page(s, const DriverAssignedScreen())),
      GoRoute(path: AppRoutes.tracking, pageBuilder: (_, s) => _page(s, const RideTrackingScreen())),
      GoRoute(path: AppRoutes.summary, pageBuilder: (_, s) => _page(s, const RideSummaryScreen())),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

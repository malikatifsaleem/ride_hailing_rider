import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/layout.dart';
import '../../../../core/widgets/map/mock_map_view.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../dev_tools/presentation/dev_menu.dart';
import '../controllers/active_ride_controller.dart';
import '../widgets/ride_widgets.dart';

class RideTrackingScreen extends ConsumerWidget {
  const RideTrackingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(activeRideControllerProvider);
    final ride = state.ride;
    if (ride == null) return const Scaffold(body: LoadingView());

    final text = Theme.of(context).textTheme;
    final eta = ride.eta;
    final total = ride.tripDuration.inSeconds;
    final progress = eta == null || total == 0 ? null : (1 - eta.inSeconds / total).clamp(0.0, 1.0);
    final driverPoint = ride.driverLocation?.point;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go(AppRoutes.home);
      },
      child: Scaffold(
        body: MapPanelLayout(
          map: MockMapView(
            markers: rideMarkers(ride),
            route: ride.route,
            fitTo: [?driverPoint, ride.destination.location],
            padding: const EdgeInsets.fromLTRB(56, 120, 56, 420),
          ),
          overlay: Stack(
            children: [
              MapBackButton(onPressed: () => context.go(AppRoutes.home)),
              const Align(alignment: Alignment.topRight, child: DevMenuButton()),
            ],
          ),
          panel: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                RideStatusHeader(
                  title: 'On the way to ${ride.destination.name}',
                  subtitle: eta == null
                      ? 'Enjoy your ride'
                      : 'Arriving in ${Formatters.duration(eta)} · ${Formatters.arrivalTime(eta)}',
                ),
                const SizedBox(height: AppSpacing.md),
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  child: LinearProgressIndicator(
                    key: const ValueKey('trip-progress'),
                    value: progress,
                    minHeight: 6,
                    color: AppColors.primary,
                    backgroundColor: AppColors.primarySoft,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                RealtimeHealthBanner(
                  connection: state.connection,
                  isLocationStale: state.isLocationStale,
                  lastLocationAt: state.lastLocationAt,
                ),
                if (ride.driver != null) DriverCard(driver: ride.driver!),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: RideActionButton(
                        icon: Icons.ios_share_rounded,
                        label: 'Share trip',
                        onPressed: () => _snack(context, 'Trip status link copied'),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: RideActionButton(
                        icon: Icons.shield_outlined,
                        label: 'Safety',
                        onPressed: () => _snack(context, 'Safety toolkit is not part of this demo'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Trips can’t be cancelled once they have started.',
                  textAlign: TextAlign.center,
                  style: text.bodySmall?.copyWith(color: AppColors.inkMuted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static void _snack(BuildContext context, String message) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/layout.dart';
import '../../../../core/widgets/map/mock_map_view.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../dev_tools/presentation/dev_menu.dart';
import '../../domain/entities/ride.dart';
import '../../domain/entities/ride_status.dart';
import '../controllers/active_ride_controller.dart';
import '../widgets/ride_widgets.dart';

class DriverAssignedScreen extends ConsumerWidget {
  const DriverAssignedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(activeRideControllerProvider);
    final ride = state.ride;
    final driver = ride?.driver;
    if (ride == null || driver == null) return const Scaffold(body: LoadingView());

    final driverPoint = ride.driverLocation?.point;
    return PopScope(
      canPop: false,
      // The ride keeps going; back just returns to the home screen.
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go(AppRoutes.home);
      },
      child: Scaffold(
        body: MapPanelLayout(
          map: MockMapView(
            markers: rideMarkers(ride),
            fitTo: [ride.pickup.location, ?driverPoint],
            padding: const EdgeInsets.fromLTRB(56, 120, 56, 470),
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
                _Header(ride: ride),
                const SizedBox(height: AppSpacing.lg),
                RealtimeHealthBanner(
                  connection: state.connection,
                  isLocationStale: state.isLocationStale,
                  lastLocationAt: state.lastLocationAt,
                ),
                DriverCard(
                  driver: driver,
                  actions: [
                    RideActionButton(
                      icon: Icons.call_outlined,
                      label: 'Call',
                      onPressed: () => _demoOnly(context, 'Calling ${driver.name}…'),
                    ),
                    RideActionButton(
                      icon: Icons.chat_bubble_outline_rounded,
                      label: 'Message',
                      onPressed: () => _demoOnly(context, 'Messaging is not part of this demo'),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                TripRouteCard(pickup: ride.pickup, destination: ride.destination, dense: true),
                const SizedBox(height: AppSpacing.lg),
                if (ride.status.canCancel)
                  SecondaryButton(
                    key: const ValueKey('cancel-ride-button'),
                    label: 'Cancel ride',
                    destructive: true,
                    isLoading: state.isCancelling,
                    onPressed: () async {
                      final confirmed = await showConfirmDialog(
                        context,
                        title: 'Cancel your ride?',
                        message: ride.status == RideStatus.driverArrived
                            ? 'Your driver is waiting. A cancellation fee may apply.'
                            : '${driver.name} is already on the way.',
                        confirmLabel: 'Cancel ride',
                        destructive: true,
                      );
                      if (confirmed) {
                        await ref.read(activeRideControllerProvider.notifier).cancelRide(reason: 'Rider cancelled');
                      }
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static void _demoOnly(BuildContext context, String message) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

class _Header extends StatelessWidget {
  const _Header({required this.ride});

  final Ride ride;

  @override
  Widget build(BuildContext context) {
    final eta = ride.eta;
    final (title, subtitle) = switch (ride.status) {
      RideStatus.driverArrived => ('Your driver has arrived', 'Meet at ${ride.pickup.name}'),
      RideStatus.driverAssigned => ('Driver assigned', '${ride.driver!.name} accepted your ride'),
      _ => ('Driver is on the way', 'Heading to ${ride.pickup.name}'),
    };
    return RideStatusHeader(
      title: title,
      subtitle: subtitle,
      trailing: ride.status == RideStatus.driverArrived || eta == null
          ? null
          : _EtaBadge(key: const ValueKey('eta-badge'), eta: eta),
    );
  }
}

class _EtaBadge extends StatelessWidget {
  const _EtaBadge({required this.eta, super.key});

  final Duration eta;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      decoration: BoxDecoration(
        color: AppColors.ink,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Column(
        children: [
          Text(
            Formatters.duration(eta).split(' ').first,
            style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800),
          ),
          Text(
            Formatters.duration(eta).split(' ').skip(1).join(' '),
            style: const TextStyle(color: Colors.white70, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

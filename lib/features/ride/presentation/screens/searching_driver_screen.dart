import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/layout.dart';
import '../../../../core/widgets/map/mock_map_view.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../dev_tools/presentation/dev_menu.dart';
import '../controllers/active_ride_controller.dart';
import '../widgets/ride_widgets.dart';

class SearchingDriverScreen extends ConsumerWidget {
  const SearchingDriverScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(activeRideControllerProvider);
    final ride = state.ride;
    if (ride == null) return const Scaffold(body: LoadingView());

    Future<void> confirmCancel() async {
      final confirmed = await showConfirmDialog(
        context,
        title: 'Cancel this request?',
        message: "We're still looking for a driver near you.",
        confirmLabel: 'Cancel request',
        destructive: true,
      );
      if (confirmed) {
        await ref.read(activeRideControllerProvider.notifier).cancelRide(reason: 'Rider cancelled while searching');
      }
    }

    return PopScope(
      canPop: false,
      // Back = "cancel request?" so a stray back press can't silently leave
      // a ride searching in the background.
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !state.isCancelling) confirmCancel();
      },
      child: Scaffold(
        body: MapPanelLayout(
          map: Stack(
            children: [
              Positioned.fill(
                child: MockMapView(
                  markers: [
                    MapMarker(id: 'pickup', position: ride.pickup.location, kind: MapMarkerKind.pickup),
                  ],
                  fitTo: [ride.pickup.location],
                  padding: const EdgeInsets.fromLTRB(40, 40, 40, 380),
                ),
              ),
              const Positioned.fill(
                bottom: 340,
                child: IgnorePointer(child: Center(child: _RadarPulse())),
              ),
            ],
          ),
          overlay: const Align(alignment: Alignment.topRight, child: DevMenuButton()),
          panel: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                RideStatusHeader(
                  title: 'Finding your driver',
                  subtitle: 'Matching you with a nearby ${categoryName(ride.category)} driver…',
                ),
                const SizedBox(height: AppSpacing.md),
                const LinearProgressIndicator(minHeight: 3, color: AppColors.primary),
                const SizedBox(height: AppSpacing.lg),
                RealtimeHealthBanner(
                  connection: state.connection,
                  isLocationStale: false,
                ),
                TripRouteCard(pickup: ride.pickup, destination: ride.destination, dense: true),
                const SizedBox(height: AppSpacing.md),
                KeyValueRow(label: 'Estimated fare', value: ride.fareEstimate.format()),
                const SizedBox(height: AppSpacing.lg),
                SecondaryButton(
                  key: const ValueKey('cancel-search-button'),
                  label: 'Cancel request',
                  destructive: true,
                  isLoading: state.isCancelling,
                  onPressed: confirmCancel,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RadarPulse extends StatefulWidget {
  const _RadarPulse();

  @override
  State<_RadarPulse> createState() => _RadarPulseState();
}

class _RadarPulseState extends State<_RadarPulse> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 2),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 220,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => Stack(
          alignment: Alignment.center,
          children: [
            for (final offset in const [0.0, 0.33, 0.66])
              Builder(builder: (context) {
                final t = (_controller.value + offset) % 1;
                return Container(
                  width: 220 * t,
                  height: 220 * t,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.primary.withValues(alpha: 0.25 * (1 - t)),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/layout.dart';
import '../../../../core/widgets/map/mock_map_view.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../dev_tools/presentation/dev_menu.dart';
import '../../../location/domain/entities/place.dart';
import '../../domain/entities/ride.dart';
import '../controllers/active_ride_controller.dart';
import '../controllers/booking_controllers.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draft = ref.watch(bookingDraftProvider);
    final pickup = draft.pickup ?? ref.watch(currentPlaceProvider).value;
    final drivers = ref.watch(nearbyDriversProvider);

    final markers = [
      if (pickup != null)
        MapMarker(id: 'me', position: pickup.location, kind: MapMarkerKind.user),
      for (final d in drivers.value ?? const [])
        MapMarker(
          id: d.id,
          position: d.location.point,
          kind: MapMarkerKind.nearbyCar,
          heading: d.location.heading,
        ),
    ];

    return Scaffold(
      body: MapPanelLayout(
        map: MockMapView(
          markers: markers,
          fitTo: pickup == null ? null : [pickup.location, ...markers.map((m) => m.position)],
          padding: const EdgeInsets.fromLTRB(32, 96, 32, 360),
        ),
        overlay: const Align(alignment: Alignment.topRight, child: DevMenuButton()),
        panel: const _HomePanel(),
      ),
    );
  }
}

class _HomePanel extends ConsumerWidget {
  const _HomePanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final draft = ref.watch(bookingDraftProvider);
    final activeRide = ref.watch(activeRideControllerProvider.select((s) => s.hasActiveRide ? s.ride : null));
    final recents = ref.watch(recentPlacesProvider);
    final driverCount = ref.watch(nearbyDriversProvider.select((d) => d.value?.length));

    void chooseDestination(Place place) {
      ref.read(bookingDraftProvider.notifier).setDestination(place);
      context.go(AppRoutes.options);
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.md, AppSpacing.lg, AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (activeRide != null) ...[
            _ActiveRideBanner(ride: activeRide),
            const SizedBox(height: AppSpacing.lg),
          ],
          Text('Where are you going?', style: text.titleLarge),
          if (driverCount != null) ...[
            const SizedBox(height: AppSpacing.xxs),
            Text(
              driverCount == 0 ? 'No cars nearby right now' : '$driverCount cars nearby',
              style: text.bodySmall?.copyWith(color: AppColors.inkMuted),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          Material(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: InkWell(
              key: const ValueKey('where-to'),
              borderRadius: BorderRadius.circular(AppRadius.md),
              onTap: activeRide != null ? null : () => context.push(AppRoutes.searchFor(LocationField.destination)),
              child: const Padding(
                padding: EdgeInsets.all(AppSpacing.lg),
                child: Row(
                  children: [
                    Icon(Icons.search_rounded),
                    SizedBox(width: AppSpacing.md),
                    Text('Where to?', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.circle, size: 14, color: AppColors.primary),
            minLeadingWidth: 20,
            title: Text(
              draft.pickup?.name ?? 'Set pickup location',
              style: text.titleSmall,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: draft.pickup == null
                ? null
                : Text(draft.pickup!.address, maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: TextButton(
              onPressed:
                  activeRide != null ? null : () => context.push(AppRoutes.searchFor(LocationField.pickup)),
              child: const Text('Change'),
            ),
          ),
          const Divider(),
          const SizedBox(height: AppSpacing.md),
          Text('Recent', style: text.labelLarge),
          const SizedBox(height: AppSpacing.xs),
          switch (recents) {
            AsyncValue(:final value?) when value.isEmpty => Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                child: Text(
                  'Places you visit will show up here for one-tap booking.',
                  style: text.bodySmall?.copyWith(color: AppColors.inkMuted),
                ),
              ),
            AsyncValue(:final value?) => Column(
                children: [
                  for (final place in value.take(3))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const CircleAvatar(
                        backgroundColor: AppColors.background,
                        child: Icon(Icons.history_rounded, color: AppColors.ink),
                      ),
                      title: Text(place.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(place.address, maxLines: 1, overflow: TextOverflow.ellipsis),
                      enabled: activeRide == null,
                      onTap: () => chooseDestination(place),
                    ),
                ],
              ),
            _ => const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                child: SkeletonBox(height: 48),
              ),
          },
        ],
      ),
    );
  }
}

class _ActiveRideBanner extends StatelessWidget {
  const _ActiveRideBanner({required this.ride});

  final Ride ride;

  @override
  Widget build(BuildContext context) {
    final route = AppRoutes.forRide(ride);
    return Material(
      color: AppColors.ink,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        key: const ValueKey('return-to-ride'),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: route == null ? null : () => context.go(route),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Row(
            children: [
              const Icon(Icons.local_taxi_rounded, color: Colors.white),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  'You have a ride in progress to ${ride.destination.name}',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: Colors.white),
            ],
          ),
        ),
      ),
    );
  }
}

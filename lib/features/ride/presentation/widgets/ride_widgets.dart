import 'package:material_ui/material_ui.dart';

import '../../../../core/realtime/realtime_connection_status.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/banners.dart';
import '../../../../core/widgets/layout.dart';
import '../../../../core/widgets/map/mock_map_view.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../location/domain/entities/place.dart';
import '../../domain/entities/driver.dart';
import '../../domain/entities/fare_estimate.dart';
import '../../domain/entities/ride.dart';
import '../../domain/entities/ride_status.dart';

IconData categoryIcon(RideCategory category) => switch (category) {
      RideCategory.economy => Icons.directions_car_filled_rounded,
      RideCategory.comfort => Icons.airline_seat_recline_extra_rounded,
      RideCategory.xl => Icons.airport_shuttle_rounded,
      RideCategory.premium => Icons.workspace_premium_rounded,
    };

String categoryName(RideCategory category) => switch (category) {
      RideCategory.economy => 'Economy',
      RideCategory.comfort => 'Comfort',
      RideCategory.xl => 'XL',
      RideCategory.premium => 'Premium',
    };

class TripRouteCard extends StatelessWidget {
  const TripRouteCard({
    required this.pickup,
    required this.destination,
    this.onTapPickup,
    this.onTapDestination,
    this.dense = false,
    super.key,
  });

  final Place? pickup;
  final Place? destination;
  final VoidCallback? onTapPickup;
  final VoidCallback? onTapDestination;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: dense ? AppSpacing.xs : AppSpacing.sm),
        child: Column(
          children: [
            _row(context, Icons.circle, AppColors.primary, 'Pickup', pickup, onTapPickup),
            Padding(
              padding: const EdgeInsets.only(left: 52),
              child: const Divider(),
            ),
            _row(context, Icons.square_rounded, AppColors.ink, 'Destination', destination,
                onTapDestination),
          ],
        ),
      ),
    );
  }

  Widget _row(
    BuildContext context,
    IconData icon,
    Color color,
    String label,
    Place? place,
    VoidCallback? onTap,
  ) {
    final text = Theme.of(context).textTheme;
    return ListTile(
      dense: dense,
      onTap: onTap,
      leading: Icon(icon, color: color, size: 14),
      minLeadingWidth: 20,
      title: Text(
        place?.name ?? 'Choose ${label.toLowerCase()}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: text.titleSmall?.copyWith(
          color: place == null ? AppColors.inkMuted : AppColors.ink,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: place == null
          ? null
          : Text(place.address, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: onTap == null ? null : const Icon(Icons.chevron_right_rounded),
    );
  }
}

class RideOptionTile extends StatelessWidget {
  const RideOptionTile({
    required this.option,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final RideOption option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final enabled = option.available;
    final eta = option.pickupEta;
    return Semantics(
      selected: selected,
      button: true,
      label: '${option.displayName}, ${option.fare.format()}',
      child: AnimatedContainer(
        duration: AppDurations.fast,
        decoration: BoxDecoration(
          color: selected ? AppColors.primarySoft : AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.border,
            width: selected ? 2 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: enabled ? onTap : null,
          child: Opacity(
            opacity: enabled ? 1 : 0.5,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    child: Icon(categoryIcon(option.category), color: AppColors.ink),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                option.displayName,
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.ellipsis,
                                style: text.titleMedium,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            const Icon(Icons.person_rounded, size: 14, color: AppColors.inkMuted),
                            Text('${option.capacity}', style: text.bodySmall),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.xxs),
                        Text(
                          !enabled
                              ? 'Unavailable nearby'
                              : eta == null
                                  ? option.description
                                  : '${Formatters.duration(eta)} away · ${option.description}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodySmall?.copyWith(color: AppColors.inkMuted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  // Price and surge badge share the trailing column so the
                  // category name keeps the full width of the middle column.
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(option.fare.format(), style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                      if (option.hasSurge) ...[
                        const SizedBox(height: AppSpacing.xxs),
                        _SurgeBadge(multiplier: option.surgeMultiplier),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SurgeBadge extends StatelessWidget {
  const _SurgeBadge({required this.multiplier});

  final double multiplier;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: AppColors.warningSoft,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.bolt_rounded, size: 12, color: AppColors.warning),
          Text(
            '${multiplier.toStringAsFixed(1)}x',
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.warning),
          ),
        ],
      ),
    );
  }
}

class RideOptionsSkeleton extends StatelessWidget {
  const RideOptionsSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < 3; i++)
          const Padding(
            padding: EdgeInsets.only(bottom: AppSpacing.sm),
            child: SkeletonBox(height: 74, radius: AppRadius.lg),
          ),
      ],
    );
  }
}

class DriverCard extends StatelessWidget {
  const DriverCard({required this.driver, this.actions, super.key});

  final Driver driver;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          children: [
            Row(
              children: [
                InitialsAvatar(name: driver.name),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(driver.name, style: text.titleMedium),
                      const SizedBox(height: AppSpacing.xxs),
                      Row(
                        children: [
                          const Icon(Icons.star_rounded, size: 16, color: AppColors.star),
                          const SizedBox(width: 2),
                          Text(Formatters.rating(driver.rating), style: text.bodySmall),
                          const SizedBox(width: AppSpacing.sm),
                          Flexible(
                            child: Text(
                              driver.vehicle.description,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.bodySmall?.copyWith(color: AppColors.inkMuted),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                PlatePill(plate: driver.vehicle.plate),
              ],
            ),
            if (actions != null && actions!.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  for (var i = 0; i < actions!.length; i++) ...[
                    if (i > 0) const SizedBox(width: AppSpacing.sm),
                    Expanded(child: actions![i]),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class PlatePill extends StatelessWidget {
  const PlatePill({required this.plate, super.key});

  final String plate;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(
        plate,
        style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1),
      ),
    );
  }
}

class RideActionButton extends StatelessWidget {
  const RideActionButton({required this.icon, required this.label, required this.onPressed, super.key});

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 18),
      label: Text(label, overflow: TextOverflow.ellipsis),
      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(44)),
    );
  }
}

class RideStatusHeader extends StatelessWidget {
  const RideStatusHeader({required this.title, this.subtitle, this.trailing, super.key});

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedSwitcher(
                duration: AppDurations.normal,
                child: Text(title, key: ValueKey(title), style: text.titleLarge),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: AppSpacing.xxs),
                Text(subtitle!, style: text.bodyMedium?.copyWith(color: AppColors.inkMuted)),
              ],
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}

class RealtimeHealthBanner extends StatelessWidget {
  const RealtimeHealthBanner({
    required this.connection,
    required this.isLocationStale,
    this.lastLocationAt,
    super.key,
  });

  final RealtimeConnectionStatus connection;
  final bool isLocationStale;
  final DateTime? lastLocationAt;

  @override
  Widget build(BuildContext context) {
    final String? message;
    if (connection == RealtimeConnectionStatus.reconnecting) {
      message = 'Reconnecting to live updates…';
    } else if (isLocationStale) {
      final ago = lastLocationAt == null ? null : DateTime.now().difference(lastLocationAt!).inSeconds;
      message = 'Driver location delayed${ago == null ? '' : ' (last update ${ago}s ago)'}. '
          'Showing the latest known position.';
    } else {
      message = null;
    }
    return AnimatedSize(
      duration: AppDurations.normal,
      child: message == null
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: InlineBanner(
                key: const ValueKey('realtime-health-banner'),
                message: message,
                tone: BannerTone.warning,
                icon: Icons.signal_wifi_statusbar_connected_no_internet_4_rounded,
              ),
            ),
    );
  }
}

List<MapMarker> rideMarkers(Ride ride) {
  final location = ride.driverLocation;
  final showDriver = ride.status.hasDriver && location != null;
  final toDestination = ride.status == RideStatus.inProgress;
  return [
    if (!toDestination)
      MapMarker(id: 'pickup', position: ride.pickup.location, kind: MapMarkerKind.pickup, label: 'Pickup'),
    if (toDestination || !ride.status.hasDriver)
      MapMarker(
        id: 'destination',
        position: ride.destination.location,
        kind: MapMarkerKind.destination,
        label: ride.destination.name,
      ),
    if (showDriver)
      MapMarker(id: 'driver', position: location.point, kind: MapMarkerKind.driver, heading: location.heading),
  ];
}

class MapBackButton extends StatelessWidget {
  const MapBackButton({required this.onPressed, this.icon = Icons.arrow_back_rounded, super.key});

  final VoidCallback onPressed;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Material(
          color: AppColors.surface,
          shape: const CircleBorder(),
          elevation: 3,
          child: IconButton(
            tooltip: 'Back',
            icon: Icon(icon),
            onPressed: onPressed,
          ),
        ),
      ),
    );
  }
}

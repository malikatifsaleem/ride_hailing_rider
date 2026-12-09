import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/layout.dart';
import '../../../../core/widgets/state_views.dart';
import '../../domain/entities/money.dart';
import '../controllers/active_ride_controller.dart';
import '../controllers/booking_controllers.dart';
import '../widgets/ride_widgets.dart';

class RideSummaryScreen extends ConsumerStatefulWidget {
  const RideSummaryScreen({super.key});

  @override
  ConsumerState<RideSummaryScreen> createState() => _RideSummaryScreenState();
}

class _RideSummaryScreenState extends ConsumerState<RideSummaryScreen> {
  int _rating = 0;
  bool _closing = false;

  Future<void> _done() async {
    if (_closing) return;
    _closing = true;
    final router = GoRouter.of(context);
    if (_rating > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Thanks for rating your driver $_rating★')),
      );
    }
    ref.read(bookingDraftProvider.notifier).resetTrip();
    await ref.read(activeRideControllerProvider.notifier).dismiss();
    router.go(AppRoutes.home);
  }

  @override
  Widget build(BuildContext context) {
    final ride = ref.watch(activeRideControllerProvider.select((s) => s.ride));
    if (ride == null) return const Scaffold(body: LoadingView());

    final text = Theme.of(context).textTheme;
    final fare = ride.finalFare;
    final driver = ride.driver;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _done();
      },
      child: Scaffold(
        backgroundColor: AppColors.surface,
        body: SafeArea(
          child: ResponsiveCenter(
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    children: [
                      const Center(
                        child: CircleAvatar(
                          radius: 36,
                          backgroundColor: AppColors.primarySoft,
                          child: Icon(Icons.check_rounded, size: 40, color: AppColors.primaryDark),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Text("You've arrived", textAlign: TextAlign.center, style: text.headlineSmall),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        ride.destination.name,
                        textAlign: TextAlign.center,
                        style: text.bodyMedium?.copyWith(color: AppColors.inkMuted),
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      Text(
                        fare?.total.format() ?? ride.fareEstimate.format(),
                        key: const ValueKey('final-fare'),
                        textAlign: TextAlign.center,
                        style: text.displaySmall?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        'Paid with ${ride.paymentMethod.label}',
                        textAlign: TextAlign.center,
                        style: text.bodySmall?.copyWith(color: AppColors.inkMuted),
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      if (fare != null)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.lg),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Fare breakdown', style: text.titleMedium),
                                const SizedBox(height: AppSpacing.sm),
                                KeyValueRow(label: 'Base fare', value: fare.baseFare.format()),
                                KeyValueRow(
                                  label: 'Distance (${Formatters.distance(fare.distanceMeters)})',
                                  value: fare.distanceFare.format(),
                                ),
                                KeyValueRow(
                                  label: 'Time (${Formatters.duration(fare.duration)})',
                                  value: fare.timeFare.format(),
                                ),
                                ..._optional('Minimum fare adjustment', fare.minimumFareAdjustment),
                                ..._optional(
                                  'High demand (${fare.surgeMultiplier.toStringAsFixed(1)}x)',
                                  fare.surgeAmount,
                                ),
                                KeyValueRow(label: 'Booking fee', value: fare.bookingFee.format()),
                                const Divider(height: AppSpacing.xl),
                                KeyValueRow(label: 'Total', value: fare.total.format(), emphasize: true),
                              ],
                            ),
                          ),
                        ),
                      const SizedBox(height: AppSpacing.lg),
                      TripRouteCard(pickup: ride.pickup, destination: ride.destination, dense: true),
                      if (driver != null) ...[
                        const SizedBox(height: AppSpacing.lg),
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.lg),
                            child: Column(
                              children: [
                                Text('How was your ride with ${driver.name}?', style: text.titleSmall),
                                const SizedBox(height: AppSpacing.sm),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    for (var i = 1; i <= 5; i++)
                                      IconButton(
                                        key: ValueKey('rate-$i'),
                                        tooltip: '$i star${i == 1 ? '' : 's'}',
                                        onPressed: () => setState(() => _rating = i),
                                        icon: Icon(
                                          i <= _rating ? Icons.star_rounded : Icons.star_outline_rounded,
                                          color: AppColors.star,
                                          size: 36,
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: PrimaryButton(
                    key: const ValueKey('summary-done-button'),
                    label: 'Done',
                    onPressed: _done,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static List<Widget> _optional(String label, Money amount) =>
      amount.isZero ? const [] : [KeyValueRow(label: label, value: amount.format())];
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/banners.dart';
import '../../../../core/widgets/layout.dart';
import '../../../../core/widgets/state_views.dart';
import '../../domain/entities/fare_estimate.dart';
import '../../domain/entities/ride.dart';
import '../controllers/active_ride_controller.dart';
import '../controllers/booking_controllers.dart';
import '../widgets/ride_widgets.dart';

class BookingConfirmationScreen extends ConsumerWidget {
  const BookingConfirmationScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final estimate = ref.watch(fareEstimateProvider);
    final isBooking = ref.watch(activeRideControllerProvider.select((s) => s.isBooking));

    // An expired quote is refreshed automatically; the user then confirms the
    // new price explicitly (we never book at a price they haven't seen).
    ref.listen(activeRideControllerProvider.select((s) => s.bookingFailure), (_, failure) {
      if (failure is ValidationFailure && failure.code == ErrorCodes.estimateExpired) {
        ref.read(fareEstimateProvider.notifier).refresh();
        ref.read(activeRideControllerProvider.notifier).clearBookingFailure();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Prices were updated. Please review and confirm again.')),
        );
      }
    });

    return PopScope(
      // Leaving mid-request would orphan the booking UI; block until settled.
      canPop: !isBooking,
      child: Scaffold(
        backgroundColor: AppColors.surface,
        appBar: AppBar(title: const Text('Confirm your ride')),
        body: switch (estimate) {
          AsyncValue(:final value?) when !estimate.isLoading => _ConfirmBody(estimate: value),
          AsyncValue(:final error?) when !estimate.isLoading => ErrorView(
              title: "Couldn't load your fare",
              message: error is Failure ? error.message : 'Please try again.',
              onRetry: () => ref.read(fareEstimateProvider.notifier).refresh(),
            ),
          _ => const LoadingView(message: 'Refreshing prices…'),
        },
      ),
    );
  }
}

class _ConfirmBody extends ConsumerWidget {
  const _ConfirmBody({required this.estimate});

  final FareEstimate estimate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final draft = ref.watch(bookingDraftProvider);
    final rideState = ref.watch(activeRideControllerProvider);
    final option = draft.category == null ? null : estimate.optionFor(draft.category!);
    final failure = rideState.bookingFailure;

    if (option == null || draft.pickup == null || draft.destination == null) {
      return const EmptyView(
        icon: Icons.route_outlined,
        title: 'Nothing to confirm',
        message: 'Go back and choose your trip and ride type.',
      );
    }

    void book() => ref.read(activeRideControllerProvider.notifier).requestRide(
          estimate: estimate,
          category: option.category,
          paymentMethod: draft.paymentMethod,
          pickup: draft.pickup!,
          destination: draft.destination!,
        );

    return ResponsiveCenter(
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: [
                TripRouteCard(pickup: draft.pickup, destination: draft.destination),
                const SizedBox(height: AppSpacing.lg),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Icon(categoryIcon(option.category), size: 32),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(option.displayName, style: text.titleMedium),
                                  Text(
                                    option.pickupEta == null
                                        ? option.description
                                        : 'Pickup in ~${Formatters.duration(option.pickupEta!)}',
                                    style: text.bodySmall?.copyWith(color: AppColors.inkMuted),
                                  ),
                                ],
                              ),
                            ),
                            Text(option.fare.format(), style: text.titleMedium),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.md),
                        const Divider(),
                        const SizedBox(height: AppSpacing.sm),
                        KeyValueRow(label: 'Distance', value: Formatters.distance(estimate.distanceMeters)),
                        KeyValueRow(label: 'Estimated trip time', value: Formatters.duration(estimate.tripDuration)),
                        if (option.hasSurge)
                          KeyValueRow(
                            label: 'High demand',
                            value: '${option.surgeMultiplier.toStringAsFixed(1)}x',
                            valueColor: AppColors.warning,
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Card(
                  child: ListTile(
                    key: const ValueKey('payment-method'),
                    leading: Icon(_paymentIcon(draft.paymentMethod)),
                    title: Text(draft.paymentMethod.label),
                    subtitle: const Text('Payment method'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: rideState.isBooking ? null : () => _pickPayment(context, ref, draft.paymentMethod),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Final fare may vary with route and waiting time. Prices are held for a few minutes.',
                  style: text.bodySmall?.copyWith(color: AppColors.inkMuted),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                children: [
                  if (failure != null && failure.code != ErrorCodes.estimateExpired) ...[
                    InlineBanner(
                      key: const ValueKey('booking-error'),
                      tone: BannerTone.danger,
                      message: failure.message,
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  PrimaryButton(
                    key: const ValueKey('confirm-booking-button'),
                    label: failure != null && failure.isRetryable
                        ? 'Try again'
                        : 'Confirm ${option.displayName}',
                    isLoading: rideState.isBooking,
                    onPressed: book,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static IconData _paymentIcon(PaymentMethod method) => switch (method) {
        PaymentMethod.cash => Icons.payments_outlined,
        PaymentMethod.card => Icons.credit_card_rounded,
        PaymentMethod.wallet => Icons.account_balance_wallet_outlined,
      };

  Future<void> _pickPayment(BuildContext context, WidgetRef ref, PaymentMethod current) async {
    final selected = await showModalBottomSheet<PaymentMethod>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final method in PaymentMethod.values)
              ListTile(
                leading: Icon(_paymentIcon(method)),
                title: Text(method.label),
                trailing: method == current ? const Icon(Icons.check_rounded, color: AppColors.primary) : null,
                onTap: () => Navigator.of(context).pop(method),
              ),
            const SizedBox(height: AppSpacing.md),
          ],
        ),
      ),
    );
    if (selected != null) ref.read(bookingDraftProvider.notifier).setPaymentMethod(selected);
  }
}

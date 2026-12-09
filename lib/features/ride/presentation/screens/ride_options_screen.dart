import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../core/error/failures.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/layout.dart';
import '../../../../core/widgets/map/mock_map_view.dart';
import '../../../../core/widgets/state_views.dart';
import '../../domain/entities/fare_estimate.dart';
import '../controllers/booking_controllers.dart';
import '../widgets/ride_widgets.dart';

class RideOptionsScreen extends ConsumerWidget {
  const RideOptionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draft = ref.watch(bookingDraftProvider);
    final estimate = ref.watch(fareEstimateProvider);

    // Keep a valid selection: default to the first available option and
    // drop a selection that became unavailable after a refresh.
    ref.listen(fareEstimateProvider, (_, next) {
      final value = next.value;
      if (value == null) return;
      final selected = ref.read(bookingDraftProvider).category;
      final option = selected == null ? null : value.optionFor(selected);
      if (option == null || !option.available) {
        final first = value.availableOptions.firstOrNull;
        if (first != null) ref.read(bookingDraftProvider.notifier).selectCategory(first.category);
      }
    });

    final pickup = draft.pickup;
    final destination = draft.destination;
    final markers = [
      if (pickup != null)
        MapMarker(id: 'pickup', position: pickup.location, kind: MapMarkerKind.pickup, label: 'Pickup'),
      if (destination != null)
        MapMarker(
          id: 'destination',
          position: destination.location,
          kind: MapMarkerKind.destination,
          label: destination.name,
        ),
    ];

    return Scaffold(
      body: MapPanelLayout(
        map: MockMapView(
          markers: markers,
          route: estimate.value?.route ?? const [],
          padding: const EdgeInsets.fromLTRB(48, 110, 48, 460),
        ),
        overlay: MapBackButton(onPressed: () => context.go(AppRoutes.home)),
        panel: _OptionsPanel(estimate: estimate),
      ),
    );
  }
}

class _OptionsPanel extends ConsumerWidget {
  const _OptionsPanel({required this.estimate});

  final AsyncValue<FareEstimate> estimate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final selected = ref.watch(bookingDraftProvider.select((d) => d.category));
    final value = estimate.value;

    final Widget body = switch (estimate) {
      AsyncValue(:final error?) when !estimate.isLoading => _EstimateError(error: error),
      AsyncValue(:final value?) when value.availableOptions.isEmpty => EmptyView(
          icon: Icons.no_crash_outlined,
          title: 'No rides available',
          message: 'All drivers near you are busy right now. Please try again in a few minutes.',
          action: SecondaryButton(
            label: 'Refresh',
            icon: Icons.refresh_rounded,
            onPressed: () => ref.read(fareEstimateProvider.notifier).refresh(),
          ),
        ),
      AsyncValue(:final value?) when !estimate.isLoading => Column(
          children: [
            for (final option in value.options)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: RideOptionTile(
                  key: ValueKey('option-${option.category.wireName}'),
                  option: option,
                  selected: option.category == selected,
                  onTap: () => ref.read(bookingDraftProvider.notifier).selectCategory(option.category),
                ),
              ),
          ],
        ),
      _ => const RideOptionsSkeleton(),
    };

    final selectedOption = selected == null ? null : value?.optionFor(selected);
    final canContinue = !estimate.isLoading && (selectedOption?.available ?? false);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.md, AppSpacing.lg, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Choose a ride', style: text.titleLarge),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  switch (value) {
                    final v? => '${Formatters.distance(v.distanceMeters)} · '
                        'about ${Formatters.duration(v.tripDuration)} trip',
                    null when estimate.hasError && !estimate.isLoading => 'Fares unavailable right now',
                    null => 'Calculating fares…',
                  },
                  style: text.bodySmall?.copyWith(color: AppColors.inkMuted),
                ),
                const SizedBox(height: AppSpacing.md),
                AnimatedSwitcher(duration: AppDurations.normal, child: body),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: PrimaryButton(
            key: const ValueKey('choose-ride-button'),
            label: selectedOption == null ? 'Choose a ride' : 'Choose ${selectedOption.displayName}',
            onPressed: canContinue ? () => context.push(AppRoutes.confirm) : null,
          ),
        ),
      ],
    );
  }
}

class _EstimateError extends ConsumerWidget {
  const _EstimateError({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final failure = error is Failure ? error as Failure : const UnknownFailure();
    if (failure is ValidationFailure) {
      return ErrorView(
        icon: Icons.wrong_location_outlined,
        title: "Can't price this trip",
        message: failure.message,
        onRetry: null,
      );
    }
    return ErrorView(
      title: failure is NetworkFailure ? "You're offline" : "Couldn't load prices",
      message: failure.message,
      icon: failure is NetworkFailure ? Icons.wifi_off_rounded : Icons.error_outline_rounded,
      onRetry: () => ref.read(fareEstimateProvider.notifier).refresh(),
    );
  }
}

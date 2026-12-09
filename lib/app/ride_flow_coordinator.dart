import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/di/core_providers.dart';
import '../core/theme/app_tokens.dart';
import '../core/widgets/banners.dart';
import '../features/ride/domain/entities/ride.dart';
import '../features/ride/domain/entities/ride_status.dart';
import '../features/ride/presentation/controllers/active_ride_controller.dart';
import '../features/ride/presentation/controllers/active_ride_state.dart';
import '../features/ride/presentation/controllers/ride_notifications.dart';
import 'router/app_router.dart';
import 'router/app_routes.dart';

final scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

class RideFlowCoordinator extends ConsumerStatefulWidget {
  const RideFlowCoordinator({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<RideFlowCoordinator> createState() => _RideFlowCoordinatorState();
}

class _RideFlowCoordinatorState extends ConsumerState<RideFlowCoordinator> {
  StreamSubscription<String>? _taps;

  @override
  void initState() {
    super.initState();
    _taps = ref.read(notificationServiceProvider).onTap.listen((_) => _openActiveRide());
  }

  @override
  void dispose() {
    _taps?.cancel();
    super.dispose();
  }

  GoRouter get _router => ref.read(appRouterProvider);

  String get _currentPath => _router.routerDelegate.currentConfiguration.uri.path;

  void _openActiveRide() {
    final route = AppRoutes.forRide(ref.read(activeRideControllerProvider).ride);
    if (route != null && route != _currentPath) _router.go(route);
  }

  void _onRideChanged(Ride? previous, Ride? next) {
    if (next == null || _currentPath == AppRoutes.splash) return;
    final previousRoute = previous?.id == next.id ? AppRoutes.forRide(previous) : null;

    if (next.status == RideStatus.cancelled) {
      if (previous?.status == RideStatus.cancelled) return;
      final cancellation = next.cancellation;
      final fee = cancellation?.fee;
      _showSnack(
        cancellation?.by == CancelledBy.rider
            ? 'Ride cancelled${fee == null ? '' : ' · ${fee.format()} cancellation fee'}'
            : cancellation?.reason ?? 'Your ride was cancelled.',
        NoticeSeverity.info,
      );
      ref.read(activeRideControllerProvider.notifier).dismiss();
      _router.go(AppRoutes.home);
      return;
    }

    final target = AppRoutes.forStatus(next.status);
    if (target != null && target != previousRoute && target != _currentPath) {
      _router.go(target);
    }
  }

  void _showSnack(String message, NoticeSeverity severity) {
    scaffoldMessengerKey.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        backgroundColor: switch (severity) {
          NoticeSeverity.error => AppColors.danger,
          NoticeSeverity.warning => const Color(0xFF92400E),
          NoticeSeverity.info => AppColors.ink,
        },
      ));
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(rideNotificationsProvider);
    ref.listen<Ride?>(activeRideControllerProvider.select((s) => s.ride), _onRideChanged);
    ref.listen(activeRideControllerProvider.select((s) => s.notice), (_, notice) {
      if (notice != null) _showSnack(notice.message, notice.severity);
    });
    final offline = ref.watch(connectivityStatusProvider.select((s) => s.value == false));

    return Stack(
      children: [
        widget.child,
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: IgnorePointer(child: Center(child: OfflineBanner(visible: offline))),
        ),
      ],
    );
  }
}

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/di/core_providers.dart';
import '../../../core/utils/result.dart';
import '../../auth/auth_providers.dart';
import '../../ride/presentation/controllers/active_ride_controller.dart';
import '../../ride/presentation/controllers/booking_controllers.dart';
import '../../ride/ride_providers.dart';

final appStartupProvider = FutureProvider<String>((ref) async {
  final notifications = ref.read(notificationServiceProvider);
  await notifications.initialize();
  unawaited(notifications.requestPermission());

  final session = await ref.read(authRepositoryProvider).ensureSignedIn();
  if (session case Err(:final failure)) throw failure;

  final draft = ref.read(bookingDraftProvider.notifier);
  if (ref.read(bookingDraftProvider).pickup == null) {
    draft.setPickup(await ref.read(currentPlaceProvider.future));
  }

  final activeRideId = await ref.read(rideRepositoryProvider).activeRideId();
  if (activeRideId != null) {
    final failure = await ref.read(activeRideControllerProvider.notifier).restore(activeRideId);
    if (failure != null) throw failure;
  }

  return AppRoutes.forRide(ref.read(activeRideControllerProvider).ride) ?? AppRoutes.home;
});

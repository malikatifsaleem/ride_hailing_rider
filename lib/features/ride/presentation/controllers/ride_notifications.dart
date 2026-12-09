import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/di/core_providers.dart';
import '../../../../core/notifications/notification_service.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/entities/ride.dart';
import '../../domain/entities/ride_status.dart';
import 'active_ride_controller.dart';

abstract final class RideNotificationPresenter {
  static const notificationId = 4201;

  static AppNotification? notificationFor(Ride? previous, Ride next) {
    if (previous != null && previous.id == next.id && previous.status == next.status) {
      return null;
    }
    final driver = next.driver;
    final car = driver == null ? '' : '${driver.vehicle.description} · ${driver.vehicle.plate}';
    AppNotification build(String title, String body, {bool ongoing = false}) => AppNotification(
          id: notificationId,
          title: title,
          body: body,
          payload: next.id,
          ongoing: ongoing,
        );

    return switch (next.status) {
      RideStatus.searching when previous != null && previous.status.hasDriver => build(
          'Your driver cancelled',
          "Don't worry, we're finding you another driver.",
        ),
      RideStatus.driverAssigned when driver != null => build(
          '${driver.name} is on the way',
          [car, if (next.eta != null) 'Arrives in ${Formatters.duration(next.eta!)}']
              .where((s) => s.isNotEmpty)
              .join(' · '),
          ongoing: true,
        ),
      RideStatus.driverArrived => build(
          'Your driver has arrived',
          'Meet ${driver?.name ?? 'your driver'} at ${next.pickup.name}. $car',
          ongoing: true,
        ),
      RideStatus.inProgress => build(
          'Trip started',
          'Heading to ${next.destination.name}'
              '${next.eta == null ? '' : ' · ${Formatters.duration(next.eta!)}'}',
          ongoing: true,
        ),
      RideStatus.completed => build(
          'Trip completed',
          next.finalFare == null
              ? 'Thanks for riding with us!'
              : 'Total ${next.finalFare!.total.format()} · Thanks for riding!',
        ),
      RideStatus.cancelled when next.cancellation?.by != CancelledBy.rider => build(
          'Ride cancelled',
          next.cancellation?.reason ?? 'Your ride was cancelled.',
        ),
      _ => null,
    };
  }
}

final rideNotificationsProvider = Provider<void>((ref) {
  final notifications = ref.watch(notificationServiceProvider);
  ref.listen(activeRideControllerProvider.select((s) => s.ride), (previous, next) {
    if (next == null) {
      notifications.cancel(RideNotificationPresenter.notificationId);
      return;
    }
    if (next.status == RideStatus.cancelled && next.cancellation?.by == CancelledBy.rider) {
      notifications.cancel(RideNotificationPresenter.notificationId);
      return;
    }
    final notification = RideNotificationPresenter.notificationFor(previous, next);
    if (notification != null) notifications.show(notification);
  });
});

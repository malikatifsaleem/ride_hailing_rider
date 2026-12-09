import '../../features/ride/domain/entities/ride.dart';
import '../../features/ride/domain/entities/ride_status.dart';

enum LocationField { pickup, destination }

abstract final class AppRoutes {
  static const splash = '/splash';
  static const home = '/';
  static const search = '/search';
  static const options = '/options';
  static const confirm = '/options/confirm';
  static const searching = '/ride/searching';
  static const driver = '/ride/driver';
  static const tracking = '/ride/tracking';
  static const summary = '/ride/summary';

  static String searchFor(LocationField field) => '$search?field=${field.name}';

  static String? forStatus(RideStatus status) => switch (status) {
        RideStatus.requested || RideStatus.searching => searching,
        RideStatus.driverAssigned || RideStatus.driverArriving || RideStatus.driverArrived => driver,
        RideStatus.inProgress => tracking,
        RideStatus.completed => summary,
        RideStatus.cancelled => null,
      };

  static String? forRide(Ride? ride) => ride == null ? null : forStatus(ride.status);

  static bool isRideRoute(String path) => path.startsWith('/ride/');
}

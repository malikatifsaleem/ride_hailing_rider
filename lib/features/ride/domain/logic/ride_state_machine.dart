import '../entities/ride_status.dart';

abstract final class RideStateMachine {
  static const Map<RideStatus, Set<RideStatus>> transitions = {
    RideStatus.requested: {
      RideStatus.searching,
      RideStatus.driverAssigned,
      RideStatus.cancelled,
    },
    RideStatus.searching: {
      RideStatus.driverAssigned,
      RideStatus.driverArriving,
      RideStatus.cancelled,
    },
    RideStatus.driverAssigned: {
      RideStatus.driverArriving,
      RideStatus.driverArrived,
      RideStatus.inProgress,
      RideStatus.searching, // driver cancelled → re-dispatch
      RideStatus.cancelled,
    },
    RideStatus.driverArriving: {
      RideStatus.driverArrived,
      RideStatus.inProgress,
      RideStatus.searching,
      RideStatus.cancelled,
    },
    RideStatus.driverArrived: {
      RideStatus.inProgress,
      RideStatus.searching,
      RideStatus.cancelled,
    },
    RideStatus.inProgress: {
      RideStatus.completed,
      RideStatus.cancelled, // e.g. safety/system cancellation mid-trip
    },
    RideStatus.completed: {},
    RideStatus.cancelled: {},
  };

  static bool canTransition(RideStatus from, RideStatus to) =>
      transitions[from]!.contains(to);

  static Set<RideStatus> nextStates(RideStatus from) => transitions[from]!;
}

enum RideStatus {
  requested('requested'),
  searching('searching'),
  driverAssigned('driver_assigned'),
  driverArriving('driver_arriving'),
  driverArrived('driver_arrived'),
  inProgress('in_progress'),
  completed('completed'),
  cancelled('cancelled');

  const RideStatus(this.wireName);

  final String wireName;

  static RideStatus? fromWire(String value) {
    for (final s in values) {
      if (s.wireName == value) return s;
    }
    return null;
  }

  bool get isTerminal => this == completed || this == cancelled;

  bool get isActive => !isTerminal;

  bool get canCancel => switch (this) {
        requested || searching || driverAssigned || driverArriving || driverArrived => true,
        inProgress || completed || cancelled => false,
      };

  bool get hasDriver => switch (this) {
        driverAssigned || driverArriving || driverArrived || inProgress => true,
        _ => false,
      };

  bool get expectsLocationUpdates => this == driverArriving || this == inProgress;

  bool get isSearching => this == requested || this == searching;
}

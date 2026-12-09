enum MockScenario {
  happyPath('happy_path', 'Happy path', 'Normal ride lifecycle'),
  driverCancels(
    'driver_cancels',
    'Driver cancels',
    'Driver cancels after accepting; ride is re-dispatched',
  ),
  locationStall(
    'location_stall',
    'Location updates stall',
    'Realtime location updates stop for ~15s mid-trip',
  ),
  noDrivers(
    'no_drivers',
    'No drivers available',
    'Search times out and the ride is cancelled by the system',
  ),
  flakyNetwork(
    'flaky_network',
    'Flaky network',
    'Every other request fails with 503 (exercises retry)',
  ),
  lostResponse(
    'lost_response',
    'Lost booking response',
    'Ride is created but the response is lost (idempotency demo)',
  ),
  malformedResponse(
    'malformed_response',
    'Malformed responses',
    'Estimate and ride endpoints return an unexpected payload',
  );

  const MockScenario(this.wireName, this.label, this.description);

  final String wireName;
  final String label;
  final String description;

  static const String header = 'x-mock-scenario';
  static const String speedHeader = 'x-mock-speed';

  static MockScenario parse(String? value) {
    for (final s in values) {
      if (s.wireName == value) return s;
    }
    return happyPath;
  }
}

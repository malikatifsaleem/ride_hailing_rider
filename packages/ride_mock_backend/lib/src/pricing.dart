library;

enum CategoryCode { economy, comfort, xl, premium }

class CategorySpec {
  const CategorySpec({
    required this.code,
    required this.displayName,
    required this.description,
    required this.capacity,
    required this.baseFare,
    required this.perKm,
    required this.perMinute,
    required this.minimumFare,
    required this.bookingFee,
  });

  final CategoryCode code;
  final String displayName;
  final String description;
  final int capacity;
  final int baseFare;
  final int perKm;
  final int perMinute;
  final int minimumFare;
  final int bookingFee;

  static const all = <CategorySpec>[
    CategorySpec(
      code: CategoryCode.economy,
      displayName: 'Economy',
      description: 'Affordable everyday rides',
      capacity: 4,
      baseFare: 500,
      perKm: 180,
      perMinute: 30,
      minimumFare: 1200,
      bookingFee: 300,
    ),
    CategorySpec(
      code: CategoryCode.comfort,
      displayName: 'Comfort',
      description: 'Newer cars with extra legroom',
      capacity: 4,
      baseFare: 700,
      perKm: 230,
      perMinute: 40,
      minimumFare: 1800,
      bookingFee: 300,
    ),
    CategorySpec(
      code: CategoryCode.xl,
      displayName: 'XL',
      description: 'Spacious rides for up to 6',
      capacity: 6,
      baseFare: 900,
      perKm: 290,
      perMinute: 50,
      minimumFare: 2500,
      bookingFee: 400,
    ),
    CategorySpec(
      code: CategoryCode.premium,
      displayName: 'Premium',
      description: 'Luxury cars, top-rated drivers',
      capacity: 4,
      baseFare: 1500,
      perKm: 420,
      perMinute: 70,
      minimumFare: 4000,
      bookingFee: 500,
    ),
  ];

  static CategorySpec? byName(String? name) {
    for (final spec in all) {
      if (spec.code.name == name) return spec;
    }
    return null;
  }
}

class FareBreakdown {
  const FareBreakdown({
    required this.baseFare,
    required this.distanceFare,
    required this.timeFare,
    required this.surgeAmount,
    required this.minimumFareAdjustment,
    required this.bookingFee,
    required this.total,
    required this.surgeMultiplier,
  });

  final int baseFare;
  final int distanceFare;
  final int timeFare;
  final int surgeAmount;
  final int minimumFareAdjustment;
  final int bookingFee;
  final int total;
  final double surgeMultiplier;
}

class FareRange {
  const FareRange(this.min, this.max);
  final int min;
  final int max;
}

class FareCalculator {
  const FareCalculator();

  static const String currency = 'AED';

  static int roundFare(num value) => ((value / 50).round()) * 50;

  double surgeFor(int availableDrivers) {
    if (availableDrivers <= 0) return 1.0;
    if (availableDrivers == 1) return 1.5;
    if (availableDrivers <= 3) return 1.2;
    return 1.0;
  }

  FareBreakdown calculate({
    required CategorySpec spec,
    required int distanceMeters,
    required int durationSeconds,
    double surgeMultiplier = 1.0,
  }) {
    if (distanceMeters < 0 || durationSeconds < 0) {
      throw ArgumentError('distance and duration must be non-negative');
    }
    if (surgeMultiplier < 1.0) {
      throw ArgumentError('surge multiplier must be >= 1.0');
    }
    final distanceFare = (spec.perKm * distanceMeters / 1000).round();
    final timeFare = (spec.perMinute * durationSeconds / 60).round();
    final subtotal = spec.baseFare + distanceFare + timeFare;
    final minimumAdjustment =
        subtotal < spec.minimumFare ? spec.minimumFare - subtotal : 0;
    final metered = subtotal + minimumAdjustment;
    final surgeAmount = (metered * (surgeMultiplier - 1)).round();
    final total = roundFare(metered + surgeAmount + spec.bookingFee);
    return FareBreakdown(
      baseFare: spec.baseFare,
      distanceFare: distanceFare,
      timeFare: timeFare,
      surgeAmount: surgeAmount,
      minimumFareAdjustment: minimumAdjustment,
      bookingFee: spec.bookingFee,
      total: total,
      surgeMultiplier: surgeMultiplier,
    );
  }

  FareRange estimateRange({
    required CategorySpec spec,
    required int distanceMeters,
    required int durationSeconds,
    double surgeMultiplier = 1.0,
  }) {
    final fare = calculate(
      spec: spec,
      distanceMeters: distanceMeters,
      durationSeconds: durationSeconds,
      surgeMultiplier: surgeMultiplier,
    ).total;
    return FareRange(roundFare(fare * 0.95), roundFare(fare * 1.15));
  }
}

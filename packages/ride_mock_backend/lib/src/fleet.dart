import 'dart:math' as math;

import 'geo.dart';
import 'pricing.dart';

class MockVehicle {
  const MockVehicle(this.make, this.model, this.color, this.plate);
  final String make;
  final String model;
  final String color;
  final String plate;

  Map<String, Object?> toJson() =>
      {'make': make, 'model': model, 'color': color, 'plate': plate};
}

class MockDriver {
  MockDriver({
    required this.id,
    required this.name,
    required this.rating,
    required this.phone,
    required this.category,
    required this.vehicle,
    required this.home,
    required this.phase,
  });

  final String id;
  final String name;
  final double rating;
  final String phone;
  final CategoryCode category;
  final MockVehicle vehicle;
  final Coord home;
  final double phase;

  Coord positionAt(DateTime time) {
    final t = time.millisecondsSinceEpoch / 1000 / 40 + phase;
    return Geo.offset(home, 180 * math.sin(t), (phase * 57) % 360);
  }

  double headingAt(DateTime time) => (phase * 57 + 90) % 360;

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'rating': rating,
        'phone': phone,
        'photoUrl': null,
        'category': category.name,
        'vehicle': vehicle.toJson(),
      };
}

class DriverFleet {
  final Map<String, List<MockDriver>> _cells = {};

  static const _firstNames = [
    'Ahmed', 'Sara', 'Omar', 'Fatima', 'Bilal', 'Aisha', 'Yusuf', 'Mariam',
    'Hamza', 'Layla', 'Imran', 'Noor', 'Khalid', 'Zara', 'Tariq', 'Hana',
  ];
  static const _lastInitials = ['K.', 'R.', 'S.', 'M.', 'A.', 'H.', 'B.', 'T.'];
  static const _colors = ['White', 'Silver', 'Black', 'Grey', 'Blue', 'Red'];
  static const _models = <CategoryCode, List<(String, String)>>{
    CategoryCode.economy: [('Toyota', 'Yaris'), ('Nissan', 'Sunny'), ('Kia', 'Rio')],
    CategoryCode.comfort: [('Toyota', 'Camry'), ('Honda', 'Accord'), ('Hyundai', 'Sonata')],
    CategoryCode.xl: [('Toyota', 'Innova'), ('Kia', 'Carnival')],
    CategoryCode.premium: [('Mercedes-Benz', 'E-Class'), ('BMW', '5 Series'), ('Lexus', 'ES')],
  };

  List<MockDriver> _cellFor(Coord center) {
    final cellLat = (center.lat * 50).round();
    final cellLng = (center.lng * 50).round();
    final key = '$cellLat:$cellLng';
    return _cells.putIfAbsent(key, () {
      final random = math.Random(cellLat * 73856093 ^ cellLng * 19349663);
      final cellCenter = Coord(cellLat / 50, cellLng / 50);
      final counts = <CategoryCode, int>{
        CategoryCode.economy: 5 + random.nextInt(4),
        CategoryCode.comfort: 2 + random.nextInt(3),
        CategoryCode.xl: 1 + random.nextInt(2),
        CategoryCode.premium: random.nextInt(3),
      };
      final drivers = <MockDriver>[];
      var n = 0;
      counts.forEach((category, count) {
        for (var i = 0; i < count; i++) {
          final models = _models[category]!;
          final (make, model) = models[random.nextInt(models.length)];
          drivers.add(MockDriver(
            id: 'drv_${key.hashCode.abs()}_${n++}',
            name:
                '${_firstNames[random.nextInt(_firstNames.length)]} ${_lastInitials[random.nextInt(_lastInitials.length)]}',
            rating: 4.5 + random.nextInt(50) / 100,
            phone: '+9715${random.nextInt(90000000) + 10000000}',
            category: category,
            vehicle: MockVehicle(
              make,
              model,
              _colors[random.nextInt(_colors.length)],
              '${String.fromCharCode(65 + random.nextInt(26))} ${random.nextInt(89999) + 10000}',
            ),
            home: Geo.offset(
              cellCenter,
              400 + random.nextDouble() * 2200,
              random.nextDouble() * 360,
            ),
            phase: random.nextDouble() * 10,
          ));
        }
      });
      return drivers;
    });
  }

  List<MockDriver> nearby(
    Coord center, {
    CategoryCode? category,
    double radiusMeters = 4000,
    DateTime? at,
  }) {
    final now = at ?? DateTime.now();
    final drivers = _cellFor(center)
        .where((d) => category == null || d.category == category)
        .where((d) => Geo.distance(d.positionAt(now), center) <= radiusMeters)
        .toList()
      ..sort((a, b) => Geo.distance(a.positionAt(now), center)
          .compareTo(Geo.distance(b.positionAt(now), center)));
    return drivers;
  }

  MockDriver? pick(
    Coord pickup,
    CategoryCode category, {
    Set<String> exclude = const {},
  }) {
    for (final driver in nearby(pickup, category: category)) {
      if (!exclude.contains(driver.id)) return driver;
    }
    return null;
  }
}

import 'dart:math' as math;

class Coord {
  const Coord(this.lat, this.lng);

  final double lat;
  final double lng;

  static Coord? tryParse(Object? json) {
    if (json is! Map) return null;
    final lat = json['lat'];
    final lng = json['lng'];
    if (lat is! num || lng is! num) return null;
    if (lat.abs() > 90 || lng.abs() > 180) return null;
    return Coord(lat.toDouble(), lng.toDouble());
  }

  Map<String, Object?> toJson() => {'lat': lat, 'lng': lng};

  @override
  String toString() => 'Coord($lat, $lng)';
}

abstract final class Geo {
  static const double _earthRadius = 6371000;

  static double distance(Coord a, Coord b) {
    final dLat = _rad(b.lat - a.lat);
    final dLng = _rad(b.lng - a.lng);
    final h = math.pow(math.sin(dLat / 2), 2) +
        math.cos(_rad(a.lat)) *
            math.cos(_rad(b.lat)) *
            math.pow(math.sin(dLng / 2), 2);
    return 2 * _earthRadius * math.asin(math.sqrt(h));
  }

  static double polylineLength(List<Coord> points) {
    var total = 0.0;
    for (var i = 1; i < points.length; i++) {
      total += distance(points[i - 1], points[i]);
    }
    return total;
  }

  static double bearing(Coord a, Coord b) {
    final y = math.sin(_rad(b.lng - a.lng)) * math.cos(_rad(b.lat));
    final x = math.cos(_rad(a.lat)) * math.sin(_rad(b.lat)) -
        math.sin(_rad(a.lat)) *
            math.cos(_rad(b.lat)) *
            math.cos(_rad(b.lng - a.lng));
    return (_deg(math.atan2(y, x)) + 360) % 360;
  }

  static Coord lerp(Coord a, Coord b, double t) =>
      Coord(a.lat + (b.lat - a.lat) * t, a.lng + (b.lng - a.lng) * t);

  static Coord offset(Coord origin, double meters, double bearingDeg) {
    final dLat = meters * math.cos(_rad(bearingDeg)) / 111320;
    final dLng = meters *
        math.sin(_rad(bearingDeg)) /
        (111320 * math.cos(_rad(origin.lat)));
    return Coord(origin.lat + dLat, origin.lng + dLng);
  }

  static List<Coord> route(Coord from, Coord to) {
    final midLng = from.lng + (to.lng - from.lng) * 0.55;
    return [
      from,
      Coord(from.lat, midLng),
      Coord(to.lat, midLng),
      to,
    ];
  }

  static List<Coord> densify(List<Coord> polyline, int count) {
    if (polyline.length < 2 || count < 2) return List.of(polyline);
    final total = polylineLength(polyline);
    if (total == 0) return List.filled(count, polyline.first);
    final result = <Coord>[];
    for (var i = 0; i < count; i++) {
      result.add(pointAlong(polyline, total * i / (count - 1)));
    }
    return result;
  }

  static Coord pointAlong(List<Coord> polyline, double meters) {
    var remaining = meters;
    for (var i = 1; i < polyline.length; i++) {
      final seg = distance(polyline[i - 1], polyline[i]);
      if (remaining <= seg || i == polyline.length - 1) {
        final t = seg == 0 ? 0.0 : (remaining / seg).clamp(0.0, 1.0);
        return lerp(polyline[i - 1], polyline[i], t);
      }
      remaining -= seg;
    }
    return polyline.last;
  }

  static double _rad(double deg) => deg * math.pi / 180;
  static double _deg(double rad) => rad * 180 / math.pi;
}

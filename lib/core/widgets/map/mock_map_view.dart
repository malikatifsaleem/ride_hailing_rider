import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../geo/geo_point.dart';
import '../../theme/app_tokens.dart';

enum MapMarkerKind { pickup, destination, driver, nearbyCar, user }

class MapMarker {
  const MapMarker({
    required this.id,
    required this.position,
    required this.kind,
    this.heading = 0,
    this.label,
  });

  final String id;
  final GeoPoint position;
  final MapMarkerKind kind;

  final double heading;
  final String? label;
}

@immutable
class MapViewport {
  const MapViewport(this.center, this.latSpan, this.lngSpan);

  final GeoPoint center;
  final double latSpan;
  final double lngSpan;

  static const _minSpan = 0.012;

  factory MapViewport.fit(Iterable<GeoPoint> points, {GeoPoint? fallback}) {
    final list = points.toList();
    if (list.isEmpty) {
      return MapViewport(fallback ?? const GeoPoint(25.1972, 55.2744), _minSpan, _minSpan);
    }
    var minLat = list.first.lat, maxLat = list.first.lat;
    var minLng = list.first.lng, maxLng = list.first.lng;
    for (final p in list) {
      minLat = math.min(minLat, p.lat);
      maxLat = math.max(maxLat, p.lat);
      minLng = math.min(minLng, p.lng);
      maxLng = math.max(maxLng, p.lng);
    }
    return MapViewport(
      GeoPoint((minLat + maxLat) / 2, (minLng + maxLng) / 2),
      math.max(maxLat - minLat, _minSpan),
      math.max(maxLng - minLng, _minSpan),
    );
  }

  static MapViewport lerp(MapViewport a, MapViewport b, double t) => MapViewport(
        GeoPoint.lerp(a.center, b.center, t),
        a.latSpan + (b.latSpan - a.latSpan) * t,
        a.lngSpan + (b.lngSpan - a.lngSpan) * t,
      );
}

class MapProjection {
  MapProjection(this.viewport, this.size, EdgeInsets padding) {
    _cosLat = math.cos(viewport.center.lat * math.pi / 180);
    final usableW = math.max(1.0, size.width - padding.horizontal);
    final usableH = math.max(1.0, size.height - padding.vertical);
    _scale = math.min(
      usableW / (viewport.lngSpan * _cosLat),
      usableH / viewport.latSpan,
    );
    _origin = Offset(
      padding.left + usableW / 2,
      padding.top + usableH / 2,
    );
  }

  final MapViewport viewport;
  final Size size;
  late final double _cosLat;
  late final double _scale;
  late final Offset _origin;

  Offset project(GeoPoint p) => Offset(
        _origin.dx + (p.lng - viewport.center.lng) * _cosLat * _scale,
        _origin.dy - (p.lat - viewport.center.lat) * _scale,
      );

  GeoPoint unproject(Offset o) => GeoPoint(
        (viewport.center.lat - (o.dy - _origin.dy) / _scale).clamp(-90, 90),
        (viewport.center.lng + (o.dx - _origin.dx) / (_cosLat * _scale)).clamp(-180, 180),
      );
}

class MockMapView extends StatefulWidget {
  const MockMapView({
    this.markers = const [],
    this.route = const [],
    this.fitTo,
    this.padding = const EdgeInsets.fromLTRB(48, 96, 48, 48),
    super.key,
  });

  final List<MapMarker> markers;
  final List<GeoPoint> route;

  final List<GeoPoint>? fitTo;
  final EdgeInsets padding;

  @override
  State<MockMapView> createState() => _MockMapViewState();
}

class _MockMapViewState extends State<MockMapView> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppDurations.markerMove,
  )..value = 1;

  late MapViewport _fromViewport = _targetViewport;
  late MapViewport _toViewport = _targetViewport;
  Map<String, GeoPoint> _fromPositions = {};
  Map<String, GeoPoint> _toPositions = {};

  MapViewport get _targetViewport => MapViewport.fit(
        widget.fitTo ?? [...widget.markers.map((m) => m.position), ...widget.route],
      );

  @override
  void initState() {
    super.initState();
    _toPositions = {for (final m in widget.markers) m.id: m.position};
    _fromPositions = _toPositions;
  }

  @override
  void didUpdateWidget(MockMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final t = Curves.easeInOut.transform(_controller.value);
    _fromViewport = MapViewport.lerp(_fromViewport, _toViewport, t);
    _fromPositions = _currentPositions(t);
    _toViewport = _targetViewport;
    _toPositions = {for (final m in widget.markers) m.id: m.position};
    _controller.forward(from: 0);
  }

  Map<String, GeoPoint> _currentPositions(double t) => {
        for (final entry in _toPositions.entries)
          entry.key: _fromPositions[entry.key] == null
              ? entry.value
              : GeoPoint.lerp(_fromPositions[entry.key]!, entry.value, t),
      };

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Map',
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          return AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final t = Curves.easeInOut.transform(_controller.value);
              final projection = MapProjection(
                MapViewport.lerp(_fromViewport, _toViewport, t),
                size,
                widget.padding,
              );
              final positions = _currentPositions(t);
              return ClipRect(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _MapPainter(projection: projection, route: widget.route),
                      ),
                    ),
                    for (final marker in widget.markers)
                      _positioned(
                        projection.project(positions[marker.id] ?? marker.position),
                        marker,
                      ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _positioned(Offset point, MapMarker marker) {
    const box = 120.0;
    return Positioned(
      left: point.dx - box / 2,
      top: point.dy - box / 2,
      width: box,
      height: box,
      child: IgnorePointer(
        child: Center(
          child: _MarkerWidget(key: ValueKey('marker-${marker.id}'), marker: marker),
        ),
      ),
    );
  }
}

class _MarkerWidget extends StatelessWidget {
  const _MarkerWidget({required this.marker, super.key});

  final MapMarker marker;

  @override
  Widget build(BuildContext context) {
    final label = marker.label;
    final pin = switch (marker.kind) {
      MapMarkerKind.pickup => _dot(AppColors.primary, 18, circle: true),
      MapMarkerKind.destination => _dot(AppColors.ink, 16, circle: false),
      MapMarkerKind.user => const _PulsingDot(),
      MapMarkerKind.driver => Transform.rotate(
          angle: marker.heading * math.pi / 180,
          child: Container(
            width: 38,
            height: 38,
            decoration: const BoxDecoration(
              color: AppColors.ink,
              shape: BoxShape.circle,
              boxShadow: AppShadows.card,
            ),
            child: const Icon(Icons.navigation_rounded, color: Colors.white, size: 22),
          ),
        ),
      MapMarkerKind.nearbyCar => Transform.rotate(
          angle: marker.heading * math.pi / 180,
          child: Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: AppColors.surface,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.border),
              boxShadow: AppShadows.card,
            ),
            child: const Icon(Icons.directions_car_filled_rounded, size: 15, color: AppColors.ink),
          ),
        ),
    };
    if (label == null) return pin;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          constraints: const BoxConstraints(maxWidth: 116),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xxs),
          decoration: BoxDecoration(
            color: AppColors.ink,
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        pin,
      ],
    );
  }

  static Widget _dot(Color color, double size, {required bool circle}) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color,
          shape: circle ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: circle ? null : BorderRadius.circular(3),
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: AppShadows.card,
        ),
      );
}

class _PulsingDot extends StatefulWidget {
  const _PulsingDot();

  @override
  State<_PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<_PulsingDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 56,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, child) => Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 16 + 40 * _c.value,
              height: 16 + 40 * _c.value,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.info.withValues(alpha: 0.25 * (1 - _c.value)),
              ),
            ),
            child!,
          ],
        ),
        child: Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            color: AppColors.info,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
          ),
        ),
      ),
    );
  }
}

class _MapPainter extends CustomPainter {
  _MapPainter({required this.projection, required this.route});

  final MapProjection projection;
  final List<GeoPoint> route;

  // Stylised coastline (geo-anchored so it pans with the map).
  static const _sea = [
    GeoPoint(25.40, 55.30),
    GeoPoint(25.27, 55.28),
    GeoPoint(25.24, 55.20),
    GeoPoint(25.16, 55.13),
    GeoPoint(25.10, 55.08),
    GeoPoint(25.05, 55.02),
    GeoPoint(24.98, 54.93),
    GeoPoint(24.90, 54.80),
    GeoPoint(25.40, 54.80),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = AppColors.mapLand);
    final topLeft = projection.unproject(Offset.zero);
    final bottomRight = projection.unproject(Offset(size.width, size.height));
    _paintParks(canvas, topLeft, bottomRight);
    _paintRoads(canvas, size, topLeft, bottomRight);
    _paintWater(canvas);
    _paintRoute(canvas);
  }

  void _paintWater(Canvas canvas) {
    final path = Path()..addPolygon(_sea.map(projection.project).toList(), true);
    canvas.drawPath(path, Paint()..color = AppColors.mapWater);
  }

  void _paintParks(Canvas canvas, GeoPoint topLeft, GeoPoint bottomRight) {
    const cell = 0.009;
    final paint = Paint()..color = AppColors.mapPark;
    final latStart = (bottomRight.lat / cell).floor();
    final latEnd = (topLeft.lat / cell).ceil();
    final lngStart = (topLeft.lng / cell).floor();
    final lngEnd = (bottomRight.lng / cell).ceil();
    if ((latEnd - latStart) * (lngEnd - lngStart) > 2500) return;
    for (var i = latStart; i <= latEnd; i++) {
      for (var j = lngStart; j <= lngEnd; j++) {
        final hash = (i * 92821) ^ (j * 68917);
        if (hash % 7 != 0) continue;
        final a = projection.project(GeoPoint(i * cell + cell * 0.2, j * cell + cell * 0.15));
        final b = projection.project(GeoPoint(i * cell + cell * 0.75, j * cell + cell * 0.7));
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromPoints(a, b), const Radius.circular(6)),
          paint,
        );
      }
    }
  }

  void _paintRoads(Canvas canvas, Size size, GeoPoint topLeft, GeoPoint bottomRight) {
    final span = (topLeft.lat - bottomRight.lat).abs();
    final minor = Paint()
      ..color = AppColors.mapRoad
      ..strokeWidth = 3;
    final major = Paint()
      ..color = AppColors.mapMajorRoad
      ..strokeWidth = 7;
    final majorCasing = Paint()
      ..color = const Color(0xFFE9D9A6)
      ..strokeWidth = 9;

    void grid(double step, List<Paint> paints) {
      if (span / step > 120) return;
      final latStart = (bottomRight.lat / step).floor();
      final latEnd = (topLeft.lat / step).ceil();
      final lngStart = (topLeft.lng / step).floor();
      final lngEnd = (bottomRight.lng / step).ceil();
      for (var i = latStart; i <= latEnd; i++) {
        final y = projection.project(GeoPoint(i * step, topLeft.lng)).dy;
        for (final p in paints) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
        }
      }
      for (var j = lngStart; j <= lngEnd; j++) {
        final x = projection.project(GeoPoint(topLeft.lat, j * step)).dx;
        for (final p in paints) {
          canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
        }
      }
    }

    grid(0.003, [minor]);
    grid(0.018, [majorCasing, major]);

    // A diagonal highway for visual interest.
    final h1 = projection.project(const GeoPoint(25.30, 55.36));
    final h2 = projection.project(const GeoPoint(24.95, 54.98));
    canvas
      ..drawLine(h1, h2, majorCasing..strokeWidth = 12)
      ..drawLine(h1, h2, major..strokeWidth = 9);
  }

  void _paintRoute(Canvas canvas) {
    if (route.length < 2) return;
    final path = Path();
    final first = projection.project(route.first);
    path.moveTo(first.dx, first.dy);
    for (final p in route.skip(1)) {
      final o = projection.project(p);
      path.lineTo(o.dx, o.dy);
    }
    canvas
      ..drawPath(
        path,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 9
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      )
      ..drawPath(
        path,
        Paint()
          ..color = AppColors.mapRoute
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
  }

  @override
  bool shouldRepaint(_MapPainter old) =>
      old.projection.viewport != projection.viewport ||
      old.projection.size != projection.size ||
      old.route != route;
}

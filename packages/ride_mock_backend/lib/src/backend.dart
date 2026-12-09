import 'dart:async';
import 'dart:math' as math;

import 'package:stream_channel/stream_channel.dart';

import 'fleet.dart';
import 'geo.dart';
import 'pricing.dart';
import 'realtime_hub.dart';
import 'records.dart';
import 'scenario.dart';

class MockRequest {
  const MockRequest({
    required this.method,
    required this.path,
    this.query = const {},
    this.headers = const {},
    this.body,
  });

  final String method;
  final String path;
  final Map<String, String> query;

  final Map<String, String> headers;
  final Object? body;
}

class MockResponse {
  const MockResponse(
    this.status,
    this.body, {
    this.headers = const {},
    this.dropConnection = false,
  });

  final int status;
  final Object? body;
  final Map<String, String> headers;

  final bool dropConnection;
}

class MockRideBackend {
  MockRideBackend({
    this.defaultSpeed = 1.0,
    this.accessTokenTtl = const Duration(minutes: 30),
    this.estimateTtl = const Duration(minutes: 5),
    FareCalculator calculator = const FareCalculator(),
    math.Random? random,
  })  : _calculator = calculator,
        _random = random ?? math.Random() {
    hub = RealtimeHub(lookupRide: (id) => _rides[id]);
  }

  final double defaultSpeed;
  final Duration accessTokenTtl;
  final Duration estimateTtl;
  final FareCalculator _calculator;
  final math.Random _random;
  final DriverFleet fleet = DriverFleet();
  late final RealtimeHub hub;

  final Map<String, Session> _accessTokens = {};
  final Map<String, String> _refreshTokens = {};
  final Map<String, EstimateRecord> _estimates = {};
  final Map<String, RideRecord> _rides = {};
  final Map<String, String> _idempotency = {};
  final Set<String> _droppedOnce = {};
  bool _flakyToggle = false;
  bool _disposed = false;
  int _idCounter = 0;

  static const _averageSpeedMps = 8.5; // ~30 km/h city traffic

  // ---------------------------------------------------------------------------
  // Public API
  // ---------------------------------------------------------------------------

  Future<MockResponse> handle(MockRequest request) async {
    try {
      return _route(request);
    } on ApiError catch (e) {
      return MockResponse(e.status, e.toJson());
    } catch (e) {
      return MockResponse(500, const ApiError(500, 'INTERNAL', 'Unexpected server error').toJson());
    }
  }

  StreamChannel<String> connectRealtime(String? token) =>
      hub.connect(userId: _sessionFor(token)?.userId);

  void attachRealtime(StreamChannel<String> channel, String? token) =>
      hub.attach(channel, userId: _sessionFor(token)?.userId);

  void expireAccessTokens() {
    for (final session in _accessTokens.values) {
      session.expiresAt = DateTime.now().subtract(const Duration(seconds: 1));
    }
  }

  Future<void> dispose() async {
    _disposed = true;
    await hub.closeAll();
  }

  // ---------------------------------------------------------------------------
  // Routing
  // ---------------------------------------------------------------------------

  MockResponse _route(MockRequest r) {
    final segments = r.path.split('/').where((s) => s.isNotEmpty).toList();
    final scenario = MockScenario.parse(r.headers[MockScenario.header]);

    if (segments.length < 2 || segments[0] != 'api') {
      throw const ApiError(404, 'NOT_FOUND', 'Unknown endpoint');
    }

    // Auth endpoints are public.
    if (segments[1] == 'auth') {
      if (r.method == 'POST' && segments.length == 3 && segments[2] == 'login') {
        return _login(r);
      }
      if (r.method == 'POST' && segments.length == 3 && segments[2] == 'refresh') {
        return _refresh(r);
      }
      throw const ApiError(404, 'NOT_FOUND', 'Unknown endpoint');
    }

    final session = _sessionFor(_bearer(r));
    if (session == null) {
      throw const ApiError(401, 'UNAUTHORIZED', 'Access token missing or expired');
    }

    if (scenario == MockScenario.flakyNetwork) {
      _flakyToggle = !_flakyToggle;
      if (_flakyToggle) {
        return MockResponse(
          503,
          const ApiError(503, 'SERVICE_UNAVAILABLE', 'Temporarily unavailable').toJson(),
          headers: const {'retry-after': '1'},
        );
      }
    }

    // /api/drivers/nearby
    if (segments[1] == 'drivers' && segments.length == 3 && segments[2] == 'nearby') {
      if (r.method != 'GET') throw _methodNotAllowed;
      return _nearby(r);
    }

    if (segments[1] == 'rides') {
      // POST /api/rides/estimate
      if (segments.length == 3 && segments[2] == 'estimate') {
        if (r.method != 'POST') throw _methodNotAllowed;
        return _estimate(r, session, scenario);
      }
      // POST /api/rides
      if (segments.length == 2) {
        if (r.method != 'POST') throw _methodNotAllowed;
        return _createRide(r, session, scenario);
      }
      // GET /api/rides/{id}
      if (segments.length == 3) {
        if (r.method != 'GET') throw _methodNotAllowed;
        return _getRide(segments[2], session, scenario);
      }
      // POST /api/rides/{id}/cancel
      if (segments.length == 4 && segments[3] == 'cancel') {
        if (r.method != 'POST') throw _methodNotAllowed;
        return _cancelRide(segments[2], session, r);
      }
    }
    throw const ApiError(404, 'NOT_FOUND', 'Unknown endpoint');
  }

  static const _methodNotAllowed =
      ApiError(405, 'METHOD_NOT_ALLOWED', 'Method not allowed');

  // ---------------------------------------------------------------------------
  // Auth
  // ---------------------------------------------------------------------------

  String? _bearer(MockRequest r) {
    final header = r.headers['authorization'];
    if (header == null || !header.startsWith('Bearer ')) return null;
    return header.substring(7);
  }

  Session? _sessionFor(String? token) {
    if (token == null) return null;
    final session = _accessTokens[token];
    if (session == null || DateTime.now().isAfter(session.expiresAt)) return null;
    return session;
  }

  MockResponse _issueTokens(String userId) {
    final access = 'atk_${_token()}';
    final refresh = 'rtk_${_token()}';
    _accessTokens[access] = Session(
      userId: userId,
      expiresAt: DateTime.now().add(accessTokenTtl),
    );
    _refreshTokens[refresh] = userId;
    return MockResponse(200, {
      'accessToken': access,
      'refreshToken': refresh,
      'expiresIn': accessTokenTtl.inSeconds,
      'user': {'id': userId, 'name': 'Demo Rider', 'phone': '+971500000000'},
    });
  }

  MockResponse _login(MockRequest r) {
    final body = _jsonBody(r);
    final phone = body['phone'];
    if (phone is! String || phone.length < 6) {
      throw const ApiError(422, 'VALIDATION_ERROR', 'A valid phone number is required');
    }
    return _issueTokens('rider_${phone.hashCode.abs()}');
  }

  MockResponse _refresh(MockRequest r) {
    final token = _jsonBody(r)['refreshToken'];
    final userId = token is String ? _refreshTokens.remove(token) : null;
    if (userId == null) {
      throw const ApiError(401, 'INVALID_REFRESH_TOKEN', 'Refresh token is invalid');
    }
    return _issueTokens(userId);
  }

  // ---------------------------------------------------------------------------
  // Drivers & estimates
  // ---------------------------------------------------------------------------

  MockResponse _nearby(MockRequest r) {
    final lat = double.tryParse(r.query['lat'] ?? '');
    final lng = double.tryParse(r.query['lng'] ?? '');
    if (lat == null || lng == null) {
      throw const ApiError(400, 'VALIDATION_ERROR', 'lat and lng query parameters are required');
    }
    final radius = double.tryParse(r.query['radius'] ?? '') ?? 4000;
    final category = r.query['category'];
    final center = Coord(lat, lng);
    final now = DateTime.now();
    final drivers = fleet.nearby(
      center,
      category: category == null ? null : CategorySpec.byName(category)?.code,
      radiusMeters: radius.clamp(100, 10000).toDouble(),
      at: now,
    );
    return MockResponse(200, {
      'drivers': [
        for (final d in drivers)
          {
            'id': d.id,
            'category': d.category.name,
            'location': d.positionAt(now).toJson(),
            'heading': d.headingAt(now),
            'etaSeconds': _etaSeconds(Geo.distance(d.positionAt(now), center)),
          },
      ],
    });
  }

  int _etaSeconds(double meters) =>
      math.max(60, (meters * 1.3 / _averageSpeedMps).round());

  MockResponse _estimate(MockRequest r, Session session, MockScenario scenario) {
    if (scenario == MockScenario.malformedResponse) {
      return const MockResponse(200, {'estimateId': 42, 'options': 'unavailable'});
    }
    final body = _jsonBody(r);
    final pickup = Coord.tryParse(body['pickup']);
    final destination = Coord.tryParse(body['destination']);
    if (pickup == null || destination == null) {
      throw const ApiError(422, 'VALIDATION_ERROR', 'pickup and destination coordinates are required');
    }
    final straight = Geo.distance(pickup, destination);
    if (straight < 200) {
      throw const ApiError(422, 'TRIP_TOO_SHORT', 'Pickup and destination are too close together');
    }
    if (straight > 120000) {
      throw const ApiError(422, 'OUT_OF_SERVICE_AREA', 'Destination is outside the service area');
    }
    final route = Geo.route(pickup, destination);
    final distance = Geo.polylineLength(route).round();
    final duration = (distance / _averageSpeedMps).round();
    final quotes = <CategoryCode, CategoryQuote>{};
    for (final spec in CategorySpec.all) {
      final drivers = fleet.nearby(pickup, category: spec.code);
      final surge = _calculator.surgeFor(drivers.length);
      quotes[spec.code] = CategoryQuote(
        spec: spec,
        range: _calculator.estimateRange(
          spec: spec,
          distanceMeters: distance,
          durationSeconds: duration,
          surgeMultiplier: surge,
        ),
        surge: surge,
        availableDrivers: drivers.length,
        pickupEtaSeconds: drivers.isEmpty
            ? null
            : _etaSeconds(Geo.distance(drivers.first.positionAt(DateTime.now()), pickup)),
      );
    }
    final estimate = EstimateRecord(
      id: 'est_${_nextId()}',
      riderId: session.userId,
      pickup: pickup,
      destination: destination,
      route: Geo.densify(route, 24),
      distanceMeters: distance,
      durationSeconds: duration,
      quotes: quotes,
      expiresAt: DateTime.now().add(estimateTtl),
    );
    _estimates[estimate.id] = estimate;
    return MockResponse(200, estimate.toJson());
  }

  // ---------------------------------------------------------------------------
  // Rides
  // ---------------------------------------------------------------------------

  MockResponse _createRide(MockRequest r, Session session, MockScenario scenario) {
    final key = r.headers['idempotency-key'];
    if (key == null || key.length < 8) {
      throw const ApiError(400, 'IDEMPOTENCY_KEY_REQUIRED', 'Idempotency-Key header is required');
    }

    // Idempotent replay: same key returns the same ride, never a second one.
    final existingId = _idempotency['${session.userId}:$key'];
    if (existingId != null) {
      return MockResponse(200, _rides[existingId]!.toJson(),
          headers: const {'idempotent-replay': 'true'});
    }

    // Business rule: one active ride per rider.
    final active = _rides.values.where(
      (ride) => ride.riderId == session.userId && !ride.isTerminal,
    );
    if (active.isNotEmpty) {
      throw ApiError(409, 'ACTIVE_RIDE_EXISTS', 'You already have an active ride',
          details: {'rideId': active.first.id});
    }

    final body = _jsonBody(r);
    final estimate = _estimates[body['estimateId']];
    if (estimate == null ||
        estimate.riderId != session.userId ||
        DateTime.now().isAfter(estimate.expiresAt)) {
      throw const ApiError(410, 'ESTIMATE_EXPIRED', 'The fare estimate has expired. Please refresh.');
    }
    final spec = CategorySpec.byName(body['category'] as String?);
    if (spec == null) {
      throw const ApiError(422, 'VALIDATION_ERROR', 'Unknown ride category');
    }
    final quote = estimate.quotes[spec.code]!;
    if (!quote.available && scenario != MockScenario.noDrivers) {
      throw const ApiError(422, 'CATEGORY_UNAVAILABLE', 'No drivers available for this category');
    }
    final payment = body['paymentMethod'];
    final speedHeader = double.tryParse(r.headers[MockScenario.speedHeader] ?? '');

    final ride = RideRecord(
      id: 'ride_${_nextId()}',
      riderId: session.userId,
      idempotencyKey: key,
      quote: quote,
      paymentMethod: payment is String ? payment : 'cash',
      pickup: estimate.pickup,
      pickupName: _text(body['pickup'], 'name', 'Pickup'),
      pickupAddress: _text(body['pickup'], 'address', 'Pinned location'),
      destination: estimate.destination,
      destinationName: _text(body['destination'], 'name', 'Destination'),
      destinationAddress: _text(body['destination'], 'address', 'Pinned location'),
      route: estimate.route,
      distanceMeters: estimate.distanceMeters,
      durationSeconds: estimate.durationSeconds,
      scenario: scenario,
      speed: (speedHeader ?? defaultSpeed).clamp(0.25, 20).toDouble(),
    );
    _rides[ride.id] = ride;
    _idempotency['${session.userId}:$key'] = ride.id;
    unawaited(_simulate(ride));

    if (scenario == MockScenario.lostResponse && _droppedOnce.add(key)) {
      return MockResponse(201, ride.toJson(), dropConnection: true);
    }
    return MockResponse(201, ride.toJson());
  }

  String _text(Object? json, String key, String fallback) {
    if (json is Map && json[key] is String) return json[key] as String;
    return fallback;
  }

  RideRecord _ownedRide(String id, Session session) {
    final ride = _rides[id];
    if (ride == null || ride.riderId != session.userId) {
      throw const ApiError(404, 'RIDE_NOT_FOUND', 'Ride not found');
    }
    return ride;
  }

  MockResponse _getRide(String id, Session session, MockScenario scenario) {
    final ride = _ownedRide(id, session);
    if (scenario == MockScenario.malformedResponse) {
      return const MockResponse(200, {'id': null, 'status': 7, 'driver': 'n/a'});
    }
    return MockResponse(200, ride.toJson());
  }

  MockResponse _cancelRide(String id, Session session, MockRequest r) {
    final ride = _ownedRide(id, session);
    switch (ride.status) {
      case WireStatus.cancelled:
        return MockResponse(200, ride.toJson()); // idempotent
      case WireStatus.completed:
        throw ApiError(409, 'RIDE_ALREADY_COMPLETED', 'This ride has already been completed',
            details: {'status': ride.status});
      case WireStatus.inProgress:
        throw ApiError(409, 'RIDE_IN_PROGRESS', 'A ride cannot be cancelled once the trip has started',
            details: {'status': ride.status});
    }
    final reason = _jsonBody(r)['reason'];
    final fee = ride.status == WireStatus.driverArrived ? 500 : 0;
    ride
      ..status = WireStatus.cancelled
      ..cancellation = {
        'by': 'rider',
        'reason': reason is String ? reason : 'Cancelled by rider',
        'fee': fee,
      }
      ..finalFare = fee > 0 ? _cancellationFare(fee) : null
      ..etaSeconds = null
      ..touch();
    hub.publish(ride, 'ride.cancelled', {
      'status': ride.status,
      'cancellation': ride.cancellation,
      'finalFare': ride.finalFare,
    });
    return MockResponse(200, ride.toJson());
  }

  Map<String, Object?> _cancellationFare(int fee) => {
        'currency': FareCalculator.currency,
        'baseFare': 0,
        'distanceFare': 0,
        'timeFare': 0,
        'surgeAmount': 0,
        'minimumFareAdjustment': 0,
        'bookingFee': 0,
        'cancellationFee': fee,
        'total': fee,
        'surgeMultiplier': 1.0,
        'distanceMeters': 0,
        'durationSeconds': 0,
      };

  // ---------------------------------------------------------------------------
  // Lifecycle simulation
  // ---------------------------------------------------------------------------

  Future<void> _sleep(RideRecord ride, double seconds) => Future.delayed(
        Duration(milliseconds: (seconds * 1000 / ride.speed).round()),
      );

  bool _alive(RideRecord ride) => !_disposed && !ride.isTerminal;

  void _transition(
    RideRecord ride,
    String status, {
    String type = 'ride.status_changed',
    Map<String, Object?> data = const {},
  }) {
    ride
      ..status = status
      ..touch();
    hub.publish(ride, type, {'status': status, 'etaSeconds': ride.etaSeconds, ...data});
  }

  void _moveDriver(RideRecord ride, Coord to, int etaSeconds) {
    final from = ride.driverLocation;
    if (from != null && Geo.distance(from, to) > 1) {
      ride.driverHeading = Geo.bearing(from, to);
    }
    ride
      ..driverLocation = to
      ..etaSeconds = etaSeconds
      ..touch();
    hub.publish(
      ride,
      'driver.location',
      {'location': ride.driverLocationJson, 'etaSeconds': etaSeconds},
      isLocationUpdate: true,
    );
  }

  Future<void> _simulate(RideRecord ride) async {
    await _sleep(ride, 1);
    if (!_alive(ride)) return;
    _transition(ride, WireStatus.searching);
    await _dispatch(ride);
  }

  Future<void> _dispatch(RideRecord ride) async {
    final noDrivers = ride.scenario == MockScenario.noDrivers;
    await _sleep(ride, noDrivers ? 15 : 4);
    if (!_alive(ride) || ride.status != WireStatus.searching) return;

    final driver = noDrivers
        ? null
        : fleet.pick(ride.pickup, ride.quote.spec.code, exclude: ride.excludedDrivers) ??
            fleet.pick(ride.pickup, CategoryCode.economy, exclude: ride.excludedDrivers);
    if (driver == null) {
      ride
        ..status = WireStatus.cancelled
        ..cancellation = {
          'by': 'system',
          'reason': 'No drivers available nearby. Please try again.',
          'fee': 0,
        }
        ..touch();
      hub.publish(ride, 'ride.cancelled', {
        'status': ride.status,
        'cancellation': ride.cancellation,
      });
      return;
    }

    // Start the driver 0.8–1.6 km away so the approach is visible.
    final start = Geo.offset(ride.pickup, 800 + _random.nextDouble() * 800,
        _random.nextDouble() * 360);
    final approach = Geo.densify(Geo.route(start, ride.pickup), 14);
    final approachSeconds = _etaSeconds(Geo.polylineLength(approach));
    ride
      ..driver = driver
      ..driverLocation = start
      ..etaSeconds = approachSeconds;
    _transition(ride, WireStatus.driverAssigned, type: 'driver.assigned', data: {
      'driver': driver.toJson(),
      'driverLocation': ride.driverLocationJson,
    });

    bool stillAssigned() => _alive(ride) && ride.driver?.id == driver.id;

    await _sleep(ride, 1.5);
    if (!stillAssigned()) return;
    _transition(ride, WireStatus.driverArriving);

    for (var i = 1; i < approach.length; i++) {
      await _sleep(ride, 1);
      if (!stillAssigned()) return;

      if (ride.scenario == MockScenario.driverCancels && !ride.driverCancelledOnce && i == 5) {
        ride
          ..driverCancelledOnce = true
          ..excludedDrivers.add(driver.id)
          ..driver = null
          ..driverLocation = null
          ..etaSeconds = null;
        _transition(ride, WireStatus.searching, type: 'driver.cancelled', data: {
          'driverId': driver.id,
          'reason': 'Your driver had to cancel. Finding you another driver.',
        });
        await _dispatch(ride);
        return;
      }
      if (ride.scenario == MockScenario.locationStall && i == 3) {
        ride.realtimeStalledUntil = DateTime.now().add(const Duration(seconds: 15));
      }
      final remaining = (approachSeconds * (1 - i / (approach.length - 1))).round();
      _moveDriver(ride, approach[i], remaining);
    }

    ride.etaSeconds = 0;
    _transition(ride, WireStatus.driverArrived);
    await _sleep(ride, 4);
    if (!stillAssigned()) return;

    ride.etaSeconds = ride.durationSeconds;
    _transition(ride, WireStatus.inProgress);

    final trip = Geo.densify(ride.route, 18);
    for (var i = 1; i < trip.length; i++) {
      await _sleep(ride, 1);
      if (!stillAssigned()) return;
      final remaining = (ride.durationSeconds * (1 - i / (trip.length - 1))).round();
      _moveDriver(ride, trip[i], remaining);
    }

    final fare = _calculator.calculate(
      spec: ride.quote.spec,
      distanceMeters: ride.distanceMeters,
      durationSeconds: ride.durationSeconds,
      surgeMultiplier: ride.quote.surge,
    );
    ride
      ..etaSeconds = null
      ..finalFare = {
        'currency': FareCalculator.currency,
        'baseFare': fare.baseFare,
        'distanceFare': fare.distanceFare,
        'timeFare': fare.timeFare,
        'surgeAmount': fare.surgeAmount,
        'minimumFareAdjustment': fare.minimumFareAdjustment,
        'bookingFee': fare.bookingFee,
        'cancellationFee': 0,
        'total': fare.total,
        'surgeMultiplier': fare.surgeMultiplier,
        'distanceMeters': ride.distanceMeters,
        'durationSeconds': ride.durationSeconds,
      };
    _transition(ride, WireStatus.completed, type: 'ride.completed', data: {
      'finalFare': ride.finalFare,
    });
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  Map<String, Object?> _jsonBody(MockRequest r) {
    final body = r.body;
    if (body is Map) return body.cast<String, Object?>();
    return const {};
  }

  String _nextId() =>
      '${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}${(++_idCounter).toRadixString(36)}';

  String _token() => List.generate(24, (_) => _random.nextInt(36).toRadixString(36)).join();
}

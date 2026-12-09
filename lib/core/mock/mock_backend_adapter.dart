import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ride_mock_backend/ride_mock_backend.dart';

import '../network/network_simulator.dart';

class MockBackendAdapter implements HttpClientAdapter {
  MockBackendAdapter({
    required MockRideBackend backend,
    required NetworkSimulator simulator,
    math.Random? random,
    this.minLatency = const Duration(milliseconds: 150),
    this.maxLatency = const Duration(milliseconds: 550),
  })  : _backend = backend,
        _simulator = simulator,
        _random = random ?? math.Random();

  final MockRideBackend _backend;
  final NetworkSimulator _simulator;
  final math.Random _random;
  final Duration minLatency;
  final Duration maxLatency;

  static const _slowLatency = Duration(seconds: 15);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (_simulator.offline) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'Simulated offline mode',
        error: const SocketException('Network is unreachable'),
      );
    }

    final latency = _simulator.slow ? _slowLatency : _randomLatency();
    final timeout = options.receiveTimeout;
    if (timeout != null && timeout > Duration.zero && latency > timeout) {
      await Future<void>.delayed(timeout);
      throw DioException.receiveTimeout(
        timeout: timeout,
        requestOptions: options,
      );
    }
    await Future<void>.delayed(latency);

    final response = await _backend.handle(MockRequest(
      method: options.method.toUpperCase(),
      path: options.uri.path,
      query: options.uri.queryParameters,
      headers: {
        for (final entry in options.headers.entries)
          if (entry.value != null) entry.key.toLowerCase(): '${entry.value}',
      },
      body: await _decodeBody(options, requestStream),
    ));

    if (response.dropConnection || _simulator.offline) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'Connection reset before the response was received',
        error: const SocketException('Connection reset by peer'),
      );
    }

    return ResponseBody.fromString(
      response.body == null ? '' : jsonEncode(response.body),
      response.status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
        for (final entry in response.headers.entries) entry.key: [entry.value],
      },
    );
  }

  Duration _randomLatency() {
    final spread = maxLatency.inMilliseconds - minLatency.inMilliseconds;
    return minLatency +
        Duration(milliseconds: spread <= 0 ? 0 : _random.nextInt(spread));
  }

  Future<Object?> _decodeBody(
    RequestOptions options,
    Stream<Uint8List>? stream,
  ) async {
    final data = options.data;
    if (data is Map || data is List) return data;
    if (stream == null) return null;
    final bytes = await stream.fold<List<int>>([], (a, b) => a..addAll(b));
    if (bytes.isEmpty) return null;
    return jsonDecode(utf8.decode(bytes));
  }

  @override
  void close({bool force = false}) {}
}

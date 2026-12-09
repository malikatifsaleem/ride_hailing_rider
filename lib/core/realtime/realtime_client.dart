import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:stream_channel/stream_channel.dart';

import 'realtime_connection_status.dart';
import 'socket_connector.dart';

export 'realtime_connection_status.dart';

typedef TokenSource = Future<String?> Function({bool forceRefresh});

class ReconnectPolicy {
  const ReconnectPolicy({
    this.baseDelay = const Duration(seconds: 1),
    this.maxDelay = const Duration(seconds: 15),
  });

  final Duration baseDelay;
  final Duration maxDelay;

  Duration delayFor(int attempt, [math.Random? random]) {
    final exp = baseDelay.inMilliseconds * math.pow(2, math.min(attempt, 6));
    final capped = math.min(exp.toDouble(), maxDelay.inMilliseconds.toDouble());
    final jitter = 0.75 + (random ?? math.Random()).nextDouble() * 0.5;
    return Duration(milliseconds: (capped * jitter).round());
  }
}

class RealtimeClient {
  RealtimeClient({
    required SocketConnector connector,
    required TokenSource tokenSource,
    this.reconnectPolicy = const ReconnectPolicy(),
    this.heartbeatInterval = const Duration(seconds: 15),
    this.heartbeatTimeout = const Duration(seconds: 8),
  })  : _connector = connector,
        _tokenSource = tokenSource;

  final SocketConnector _connector;
  final TokenSource _tokenSource;
  final ReconnectPolicy reconnectPolicy;
  final Duration heartbeatInterval;
  final Duration heartbeatTimeout;

  final _statusController =
      StreamController<RealtimeConnectionStatus>.broadcast();
  final Map<String, StreamController<Map<String, dynamic>>> _rooms = {};

  RealtimeConnectionStatus _status = RealtimeConnectionStatus.idle;
  StreamChannel<String>? _channel;
  StreamSubscription<String>? _channelSub;
  Timer? _reconnectTimer;
  Timer? _heartbeatTimer;
  Timer? _pongTimer;
  int _attempt = 0;
  bool _connecting = false;
  bool _forceTokenRefresh = false;
  bool _disposed = false;

  RealtimeConnectionStatus get status => _status;
  Stream<RealtimeConnectionStatus> get statusChanges => _statusController.stream;

  Stream<Map<String, dynamic>> events(String rideId) {
    late final StreamController<Map<String, dynamic>> controller;
    controller = StreamController<Map<String, dynamic>>(
      onListen: () {
        final previous = _rooms[rideId];
        _rooms[rideId] = controller;
        if (previous != null && previous != controller) previous.close();
        if (_channel != null) {
          _send({'type': 'subscribe', 'rideId': rideId});
        } else {
          _ensureConnected();
        }
      },
      onCancel: () {
        if (_rooms[rideId] == controller) {
          _rooms.remove(rideId);
          _send({'type': 'unsubscribe', 'rideId': rideId});
        }
        if (_rooms.isEmpty) _disconnect();
      },
    );
    return controller.stream;
  }

  Future<void> reconnectNow({bool force = false}) async {
    if (_disposed || _rooms.isEmpty) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _attempt = 0;
    if (_channel != null) {
      if (!force) {
        _sendPing();
        return;
      }
      await _teardownChannel();
    }
    if (!_connecting) await _connect();
  }

  Future<void> dispose() async {
    _disposed = true;
    await _disconnect();
    for (final room in _rooms.values.toList()) {
      await room.close();
    }
    _rooms.clear();
    await _statusController.close();
  }

  // ---------------------------------------------------------------------------

  void _setStatus(RealtimeConnectionStatus status) {
    if (_status == status || _statusController.isClosed) return;
    _status = status;
    _statusController.add(status);
  }

  void _ensureConnected() {
    if (_channel != null || _connecting || _disposed) return;
    if (_reconnectTimer?.isActive ?? false) return;
    _connect();
  }

  Future<void> _connect() async {
    if (_disposed) return;
    _connecting = true;
    _setStatus(_attempt == 0
        ? RealtimeConnectionStatus.connecting
        : RealtimeConnectionStatus.reconnecting);
    try {
      final token = await _tokenSource(forceRefresh: _forceTokenRefresh);
      _forceTokenRefresh = false;
      if (token == null) {
        throw const RealtimeConnectException('Not authenticated');
      }
      final channel = await _connector.connect(token);
      _connecting = false;
      if (_disposed || _rooms.isEmpty) {
        await channel.sink.close();
        _setStatus(RealtimeConnectionStatus.idle);
        return;
      }
      _channel = channel;
      _attempt = 0;
      _channelSub = channel.stream.listen(
        _onFrame,
        onError: (Object _) => _onConnectionLost(),
        onDone: _onConnectionLost,
        cancelOnError: true,
      );
      _setStatus(RealtimeConnectionStatus.connected);
      for (final rideId in _rooms.keys) {
        _send({'type': 'subscribe', 'rideId': rideId});
      }
      _startHeartbeat();
    } catch (e) {
      _connecting = false;
      debugPrint('[realtime] connect failed: $e');
      _scheduleReconnect();
    }
  }

  void _onFrame(String frame) {
    _pongTimer?.cancel();
    final Object? decoded;
    try {
      decoded = jsonDecode(frame);
    } on FormatException {
      debugPrint('[realtime] dropped malformed frame');
      return;
    }
    if (decoded is! Map) return;
    switch (decoded['type']) {
      case 'event':
        final event = decoded['event'];
        if (event is Map && event['rideId'] is String) {
          final room = _rooms[event['rideId']];
          if (room != null && !room.isClosed) {
            room.add(event.cast<String, dynamic>());
          }
        }
      case 'error':
        debugPrint('[realtime] server error: ${decoded['code']} ${decoded['message']}');
        if (decoded['code'] == 'UNAUTHORIZED') _forceTokenRefresh = true;
      default:
        break; // pong / subscribed / unknown types are ignored.
    }
  }

  void _onConnectionLost() {
    _teardownChannel();
    if (_disposed) return;
    if (_rooms.isEmpty) {
      _setStatus(RealtimeConnectionStatus.idle);
    } else {
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    if (_disposed || _rooms.isEmpty) {
      _setStatus(RealtimeConnectionStatus.idle);
      return;
    }
    if (_reconnectTimer?.isActive ?? false) return;
    _setStatus(RealtimeConnectionStatus.reconnecting);
    final delay = reconnectPolicy.delayFor(_attempt++);
    debugPrint('[realtime] reconnecting in ${delay.inMilliseconds}ms');
    _reconnectTimer = Timer(delay, () {
      _reconnectTimer = null;
      if (_channel == null && !_connecting) _connect();
    });
  }

  void _startHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(heartbeatInterval, (_) => _sendPing());
  }

  void _sendPing() {
    if (_channel == null) return;
    _send({'type': 'ping'});
    _pongTimer?.cancel();
    _pongTimer = Timer(heartbeatTimeout, () {
      debugPrint('[realtime] heartbeat timed out; recycling connection');
      _onConnectionLost();
    });
  }

  void _send(Map<String, Object?> message) {
    try {
      _channel?.sink.add(jsonEncode(message));
    } catch (_) {
      _onConnectionLost();
    }
  }

  Future<void> _teardownChannel() async {
    _heartbeatTimer?.cancel();
    _pongTimer?.cancel();
    final sub = _channelSub;
    final channel = _channel;
    _channelSub = null;
    _channel = null;
    await sub?.cancel();
    // Don't await: closing a half-open socket can take arbitrarily long.
    channel?.sink.close().ignore();
  }

  Future<void> _disconnect() async {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    await _teardownChannel();
    _setStatus(RealtimeConnectionStatus.idle);
  }
}

import 'dart:async';
import 'dart:convert';

import 'package:stream_channel/stream_channel.dart';

import 'records.dart';

class RealtimeHub {
  RealtimeHub({required this.lookupRide});

  final RideRecord? Function(String rideId) lookupRide;
  final Set<_Connection> _connections = {};
  int _eventCounter = 0;

  int get connectionCount => _connections.length;

  StreamChannel<String> connect({required String? userId}) {
    final controller = StreamChannelController<String>(sync: false);
    attach(controller.local, userId: userId);
    return controller.foreign;
  }

  void attach(StreamChannel<String> channel, {required String? userId}) {
    if (userId == null) {
      channel.sink.add(jsonEncode({
        'type': 'error',
        'code': 'UNAUTHORIZED',
        'message': 'Missing or invalid token',
      }));
      channel.sink.close();
      return;
    }
    final connection = _Connection(channel, userId);
    _connections.add(connection);
    connection.subscription = channel.stream.listen(
      (frame) => _onFrame(connection, frame),
      onDone: () => _connections.remove(connection),
      onError: (_) => _connections.remove(connection),
      cancelOnError: true,
    );
  }

  void _onFrame(_Connection connection, String frame) {
    Map<String, Object?> message;
    try {
      message = (jsonDecode(frame) as Map).cast<String, Object?>();
    } catch (_) {
      connection.send({'type': 'error', 'code': 'BAD_FRAME', 'message': 'Invalid JSON'});
      return;
    }
    switch (message['type']) {
      case 'ping':
        connection.send({'type': 'pong'});
      case 'subscribe':
        final rideId = message['rideId'];
        final ride = rideId is String ? lookupRide(rideId) : null;
        if (ride == null || ride.riderId != connection.userId) {
          connection.send({
            'type': 'error',
            'code': 'RIDE_NOT_FOUND',
            'message': 'Cannot subscribe to ride $rideId',
          });
          return;
        }
        connection.rides.add(ride.id);
        connection.send({'type': 'subscribed', 'rideId': ride.id});
        // Snapshot lets the client reconcile anything it missed while offline.
        connection.send(_envelope(ride, 'ride.snapshot', {'ride': ride.toJson()}));
      case 'unsubscribe':
        connection.rides.remove(message['rideId']);
      default:
        connection.send({
          'type': 'error',
          'code': 'UNKNOWN_MESSAGE',
          'message': 'Unsupported message type ${message['type']}',
        });
    }
  }

  Map<String, Object?> _envelope(
    RideRecord ride,
    String type,
    Map<String, Object?> data,
  ) =>
      {
        'type': 'event',
        'event': {
          'id': 'evt_${++_eventCounter}',
          'rideId': ride.id,
          'type': type,
          'version': ride.version,
          'occurredAt': DateTime.now().toUtc().toIso8601String(),
          'data': data,
        },
      };

  void publish(
    RideRecord ride,
    String type,
    Map<String, Object?> data, {
    bool isLocationUpdate = false,
  }) {
    if (isLocationUpdate && ride.realtimeStalled) return;
    final envelope = _envelope(ride, type, data);
    for (final connection in _connections.toList()) {
      if (connection.rides.contains(ride.id)) connection.send(envelope);
    }
  }

  Future<void> closeAll() async {
    for (final connection in _connections.toList()) {
      await connection.close();
    }
    _connections.clear();
  }
}

class _Connection {
  _Connection(this.channel, this.userId);

  final StreamChannel<String> channel;
  final String userId;
  final Set<String> rides = {};
  StreamSubscription<String>? subscription;
  bool _closed = false;

  void send(Map<String, Object?> message) {
    if (_closed) return;
    try {
      channel.sink.add(jsonEncode(message));
    } catch (_) {
      _closed = true;
    }
  }

  Future<void> close() async {
    _closed = true;
    await subscription?.cancel();
    await channel.sink.close();
  }
}

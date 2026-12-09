import 'dart:async';

import 'package:ride_mock_backend/ride_mock_backend.dart';
import 'package:stream_channel/stream_channel.dart';

import '../network/network_simulator.dart';
import '../realtime/socket_connector.dart';

class MockSocketConnector implements SocketConnector {
  MockSocketConnector({
    required MockRideBackend backend,
    required NetworkSimulator simulator,
  })  : _backend = backend,
        _simulator = simulator;

  final MockRideBackend _backend;
  final NetworkSimulator _simulator;

  @override
  Future<StreamChannel<String>> connect(String accessToken) async {
    await Future<void>.delayed(const Duration(milliseconds: 120));
    if (_simulator.offline) {
      throw const RealtimeConnectException('Network is unreachable');
    }

    final server = _backend.connectRealtime(accessToken);
    final incoming = StreamController<String>();
    final outgoing = StreamController<String>();
    StreamSubscription<NetworkSimulator>? networkSub;
    var closed = false;

    Future<void> close({Object? error}) async {
      if (closed) return;
      closed = true;
      await networkSub?.cancel();
      if (error != null && !incoming.isClosed) incoming.addError(error);
      await incoming.close();
      await server.sink.close();
    }

    server.stream.listen(
      (frame) {
        if (!incoming.isClosed) incoming.add(frame);
      },
      onError: (Object e) => close(error: e),
      onDone: close,
    );
    outgoing.stream.listen(
      (frame) {
        if (!closed) server.sink.add(frame);
      },
      onDone: close,
    );
    networkSub = _simulator.changes.listen((s) {
      if (s.offline) {
        close(error: const RealtimeConnectException('Connection lost'));
      }
    });

    return StreamChannel<String>(incoming.stream, outgoing.sink);
  }
}

import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

import 'network_simulator.dart';

abstract interface class ConnectivityService {
  Future<bool> isOnline();
  Stream<bool> get onStatusChange;
}

class PlatformConnectivityService implements ConnectivityService {
  PlatformConnectivityService({
    Connectivity? connectivity,
    NetworkSimulator? simulator,
  })  : _connectivity = connectivity ?? Connectivity(),
        _simulator = simulator;

  final Connectivity _connectivity;
  final NetworkSimulator? _simulator;
  bool _platformOnline = true;

  static bool _hasNetwork(List<ConnectivityResult> results) =>
      results.any((r) => r != ConnectivityResult.none);

  bool get _simulatedOffline => _simulator?.offline ?? false;

  @override
  Future<bool> isOnline() async {
    try {
      _platformOnline = _hasNetwork(await _connectivity.checkConnectivity());
    } catch (_) {
      // Plugin unavailable (tests/unsupported platforms): assume online.
      _platformOnline = true;
    }
    return _platformOnline && !_simulatedOffline;
  }

  @override
  Stream<bool> get onStatusChange {
    late final StreamController<bool> controller;
    final subscriptions = <StreamSubscription<Object?>>[];
    bool? last;

    void emit() {
      final value = _platformOnline && !_simulatedOffline;
      if (value != last) {
        last = value;
        controller.add(value);
      }
    }

    controller = StreamController<bool>(
      onListen: () async {
        await isOnline();
        emit();
        try {
          subscriptions.add(_connectivity.onConnectivityChanged.listen(
            (results) {
              _platformOnline = _hasNetwork(results);
              emit();
            },
            onError: (_) {},
          ));
        } catch (_) {}
        final simulator = _simulator;
        if (simulator != null) {
          subscriptions.add(simulator.changes.listen((_) => emit()));
        }
      },
      onCancel: () async {
        for (final s in subscriptions) {
          await s.cancel();
        }
      },
    );
    return controller.stream;
  }
}

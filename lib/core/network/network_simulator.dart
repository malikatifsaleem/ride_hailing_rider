import 'dart:async';

class NetworkSimulator {
  final _controller = StreamController<NetworkSimulator>.broadcast();

  bool _offline = false;
  bool _slow = false;

  bool get offline => _offline;
  bool get slow => _slow;

  Stream<NetworkSimulator> get changes => _controller.stream;

  set offline(bool value) {
    if (_offline == value) return;
    _offline = value;
    _controller.add(this);
  }

  set slow(bool value) {
    if (_slow == value) return;
    _slow = value;
    _controller.add(this);
  }

  Future<void> dispose() => _controller.close();
}

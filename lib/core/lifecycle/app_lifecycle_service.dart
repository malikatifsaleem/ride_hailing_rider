import 'dart:async';

import 'package:flutter/widgets.dart';

abstract interface class AppLifecycleService {
  Stream<AppLifecycleState> get changes;
  void dispose();
}

class FlutterAppLifecycleService implements AppLifecycleService {
  FlutterAppLifecycleService() {
    _listener = AppLifecycleListener(onStateChange: _controller.add);
  }

  final _controller = StreamController<AppLifecycleState>.broadcast();
  late final AppLifecycleListener _listener;

  @override
  Stream<AppLifecycleState> get changes => _controller.stream;

  @override
  void dispose() {
    _listener.dispose();
    _controller.close();
  }
}

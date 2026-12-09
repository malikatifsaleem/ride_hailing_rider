import 'dart:io';

import 'package:ride_mock_backend/ride_mock_backend.dart';
import 'package:ride_mock_backend/shelf_server.dart';
import 'package:shelf/shelf_io.dart' as io;

Future<void> main(List<String> args) async {
  int port = 8080;
  double speed = 1.0;
  for (var i = 0; i < args.length - 1; i++) {
    if (args[i] == '--port') port = int.parse(args[i + 1]);
    if (args[i] == '--speed') speed = double.parse(args[i + 1]);
  }
  final backend = MockRideBackend(defaultSpeed: speed);
  final server = await io.serve(
    createMockServerHandler(backend),
    InternetAddress.anyIPv4,
    port,
  );
  stdout.writeln('Mock ride backend listening on http://${server.address.host}:${server.port}');
  stdout.writeln('WebSocket endpoint: ws://${server.address.host}:${server.port}/ws?token=<accessToken>');
  ProcessSignal.sigint.watch().listen((_) async {
    await backend.dispose();
    await server.close(force: true);
    exit(0);
  });
}

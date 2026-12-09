library;

import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:shelf_web_socket/shelf_web_socket.dart';

import 'src/backend.dart';

Handler createMockServerHandler(MockRideBackend backend) {
  return const Pipeline()
      .addMiddleware(logRequests())
      .addHandler((Request request) async {
    if (request.url.path == 'ws') {
      final token = request.url.queryParameters['token'];
      return webSocketHandler(
        (webSocket, _) => backend.attachRealtime(webSocket.cast<String>(), token),
        pingInterval: const Duration(seconds: 20),
      )(request);
    }

    Object? body;
    final raw = await request.readAsString();
    if (raw.isNotEmpty) {
      try {
        body = jsonDecode(raw);
      } on FormatException {
        return _json(400, {
          'error': {'code': 'BAD_REQUEST', 'message': 'Body must be valid JSON'},
        });
      }
    }

    final response = await backend.handle(MockRequest(
      method: request.method,
      path: '/${request.url.path}',
      query: request.url.queryParameters,
      headers: {
        for (final e in request.headers.entries) e.key.toLowerCase(): e.value,
      },
      body: body,
    ));

    if (response.dropConnection) {
      // The ride was created, but we simulate a gateway timeout so the client
      // cannot know that; its idempotent retry must return the same ride.
      return _json(504, {
        'error': {'code': 'GATEWAY_TIMEOUT', 'message': 'Upstream timed out'},
      });
    }
    return _json(response.status, response.body, response.headers);
  });
}

Response _json(int status, Object? body, [Map<String, String> headers = const {}]) =>
    Response(
      status,
      body: body == null ? null : jsonEncode(body),
      headers: {'content-type': 'application/json', ...headers},
    );

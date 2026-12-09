import 'package:stream_channel/stream_channel.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

abstract interface class SocketConnector {
  Future<StreamChannel<String>> connect(String accessToken);
}

class RealtimeConnectException implements Exception {
  const RealtimeConnectException(this.message);
  final String message;

  @override
  String toString() => 'RealtimeConnectException: $message';
}

class WebSocketConnector implements SocketConnector {
  WebSocketConnector(this.endpoint, {this.connectTimeout = const Duration(seconds: 8)});

  final Uri endpoint;
  final Duration connectTimeout;

  @override
  Future<StreamChannel<String>> connect(String accessToken) async {
    final uri = endpoint.replace(
      queryParameters: {...endpoint.queryParameters, 'token': accessToken},
    );
    final channel = WebSocketChannel.connect(uri);
    try {
      await channel.ready.timeout(connectTimeout);
    } catch (e) {
      await channel.sink.close();
      throw RealtimeConnectException('WebSocket connect failed: $e');
    }
    return channel.cast<String>();
  }
}

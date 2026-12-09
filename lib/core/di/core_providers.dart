import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ride_mock_backend/ride_mock_backend.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';
import '../lifecycle/app_lifecycle_service.dart';
import '../mock/dev_settings.dart';
import '../mock/mock_backend_adapter.dart';
import '../mock/mock_socket_connector.dart';
import '../network/api_client.dart';
import '../network/connectivity_service.dart';
import '../network/interceptors/auth_interceptor.dart';
import '../network/interceptors/compact_log_interceptor.dart';
import '../network/interceptors/dev_headers_interceptor.dart';
import '../network/interceptors/retry_interceptor.dart';
import '../network/network_simulator.dart';
import '../network/retry_policy.dart';
import '../notifications/notification_service.dart';
import '../realtime/realtime_client.dart';
import '../realtime/socket_connector.dart';
import '../storage/token_storage.dart';

// Composition root for infrastructure. Every dependency is a provider, so any
// of them can be replaced with a fake via `ProviderScope(overrides: ...)`.

final appConfigProvider = Provider<AppConfig>((ref) => AppConfig.fromEnvironment());

final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('sharedPreferencesProvider must be overridden'),
);

final accessTokenSourceProvider = Provider<AccessTokenProvider>(
  (ref) => throw UnimplementedError('accessTokenSourceProvider must be overridden'),
);

final tokenStorageProvider = Provider<TokenStorage>((ref) => SecureTokenStorage());

final networkSimulatorProvider = Provider<NetworkSimulator>((ref) {
  final simulator = NetworkSimulator();
  ref.onDispose(simulator.dispose);
  return simulator;
});

final mockBackendProvider = Provider<MockRideBackend>((ref) {
  final backend = MockRideBackend();
  ref.onDispose(backend.dispose);
  return backend;
});

final connectivityServiceProvider = Provider<ConnectivityService>(
  (ref) => PlatformConnectivityService(simulator: ref.watch(networkSimulatorProvider)),
);

final connectivityStatusProvider = StreamProvider<bool>(
  (ref) => ref.watch(connectivityServiceProvider).onStatusChange,
);

final notificationServiceProvider = Provider<NotificationService>(
  (ref) => LocalNotificationService(),
);

final appLifecycleServiceProvider = Provider<AppLifecycleService>((ref) {
  final service = FlutterAppLifecycleService();
  ref.onDispose(service.dispose);
  return service;
});

Dio _createDio(Ref ref) {
  final config = ref.watch(appConfigProvider);
  final dio = Dio(BaseOptions(
    baseUrl: config.apiBaseUrl,
    connectTimeout: config.connectTimeout,
    receiveTimeout: config.receiveTimeout,
    sendTimeout: config.sendTimeout,
    contentType: Headers.jsonContentType,
    responseType: ResponseType.json,
  ));
  if (AppConfig.kUseMockBackend && config.useMockBackend) {
    dio.httpClientAdapter = MockBackendAdapter(
      backend: ref.watch(mockBackendProvider),
      simulator: ref.watch(networkSimulatorProvider),
    );
  }
  if (config.enableDevTools) {
    dio.interceptors.add(DevHeadersInterceptor(() => ref.read(devSettingsProvider).headers));
  }
  return dio;
}

void _addCommonInterceptors(Dio dio, AppConfig config) {
  dio.interceptors.add(RetryInterceptor(dio: dio, policy: const RetryPolicy()));
  if (config.enableHttpLogs && kDebugMode) {
    dio.interceptors.add(CompactLogInterceptor());
  }
}

final publicApiClientProvider = Provider<ApiClient>((ref) {
  final dio = _createDio(ref);
  _addCommonInterceptors(dio, ref.watch(appConfigProvider));
  return ApiClient(dio);
});

final apiClientProvider = Provider<ApiClient>((ref) {
  final dio = _createDio(ref);
  dio.interceptors.add(AuthInterceptor(dio: dio, tokens: ref.watch(accessTokenSourceProvider)));
  _addCommonInterceptors(dio, ref.watch(appConfigProvider));
  return ApiClient(dio);
});

final socketConnectorProvider = Provider<SocketConnector>((ref) {
  final config = ref.watch(appConfigProvider);
  if (AppConfig.kUseMockBackend && config.useMockBackend) {
    return MockSocketConnector(
      backend: ref.watch(mockBackendProvider),
      simulator: ref.watch(networkSimulatorProvider),
    );
  }
  return WebSocketConnector(Uri.parse(config.wsUrl), connectTimeout: config.connectTimeout);
});

final realtimeClientProvider = Provider<RealtimeClient>((ref) {
  final tokens = ref.watch(accessTokenSourceProvider);
  final client = RealtimeClient(
    connector: ref.watch(socketConnectorProvider),
    tokenSource: ({bool forceRefresh = false}) =>
        forceRefresh ? tokens.refreshAccessToken() : tokens.accessToken(),
  );
  ref.onDispose(client.dispose);
  return client;
});

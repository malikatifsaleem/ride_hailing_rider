enum AppEnvironment {
  dev,
  local,
  prod;

  static AppEnvironment parse(String value) => AppEnvironment.values
      .firstWhere((e) => e.name == value, orElse: () => AppEnvironment.dev);
}

class AppConfig {
  const AppConfig({
    required this.environment,
    required this.apiBaseUrl,
    required this.wsUrl,
    required this.useMockBackend,
    required this.enableDevTools,
    required this.enableHttpLogs,
    this.connectTimeout = const Duration(seconds: 8),
    this.receiveTimeout = const Duration(seconds: 10),
    this.sendTimeout = const Duration(seconds: 10),
    this.locationStaleAfter = const Duration(seconds: 6),
    this.nearbyDriversRefresh = const Duration(seconds: 8),
  });

  factory AppConfig.fromEnvironment() {
    const env = String.fromEnvironment('APP_ENV', defaultValue: 'dev');
    return const AppConfig(
      environment: env == 'prod'
          ? AppEnvironment.prod
          : env == 'local'
              ? AppEnvironment.local
              : AppEnvironment.dev,
      apiBaseUrl: String.fromEnvironment(
        'API_BASE_URL',
        defaultValue: 'https://mock.local',
      ),
      wsUrl: String.fromEnvironment(
        'WS_URL',
        defaultValue: 'wss://mock.local/ws',
      ),
      useMockBackend: kUseMockBackend,
      enableDevTools: bool.fromEnvironment(
        'ENABLE_DEV_TOOLS',
        defaultValue: true,
      ),
      enableHttpLogs: bool.fromEnvironment('ENABLE_HTTP_LOGS'),
    );
  }

  static const bool kUseMockBackend = bool.fromEnvironment(
    'USE_MOCK_BACKEND',
    defaultValue: true,
  );

  final AppEnvironment environment;
  final String apiBaseUrl;
  final String wsUrl;
  final bool useMockBackend;
  final bool enableDevTools;
  final bool enableHttpLogs;
  final Duration connectTimeout;
  final Duration receiveTimeout;
  final Duration sendTimeout;

  final Duration locationStaleAfter;
  final Duration nearbyDriversRefresh;

  bool get isProduction => environment == AppEnvironment.prod;
}

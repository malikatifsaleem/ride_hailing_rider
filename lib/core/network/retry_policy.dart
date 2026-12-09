import 'dart:math' as math;

import 'package:dio/dio.dart';

class RetryPolicy {
  const RetryPolicy({
    this.maxRetries = 3,
    this.baseDelay = const Duration(milliseconds: 400),
    this.maxDelay = const Duration(seconds: 4),
    this.retryableStatusCodes = const {408, 429, 502, 503, 504},
  });

  final int maxRetries;
  final Duration baseDelay;
  final Duration maxDelay;
  final Set<int> retryableStatusCodes;

  static const _idempotentMethods = {'GET', 'HEAD', 'OPTIONS', 'PUT', 'DELETE'};

  static const safeToRetryKey = 'safe_to_retry';

  bool isSafeToRetry(RequestOptions options) {
    if (_idempotentMethods.contains(options.method.toUpperCase())) return true;
    if (options.extra[safeToRetryKey] == true) return true;
    return options.headers.keys
        .any((k) => k.toLowerCase() == 'idempotency-key');
  }

  bool shouldRetry(DioException error, int attempt) {
    if (attempt >= maxRetries) return false;
    if (!isSafeToRetry(error.requestOptions)) return false;
    return switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout ||
      DioExceptionType.connectionError =>
        true,
      DioExceptionType.badResponse =>
        retryableStatusCodes.contains(error.response?.statusCode),
      _ => false,
    };
  }

  Duration delayFor(int attempt, {Duration? retryAfter, math.Random? random}) {
    if (retryAfter != null) {
      return retryAfter > maxDelay ? maxDelay : retryAfter;
    }
    final exp = baseDelay.inMilliseconds * math.pow(2, attempt);
    final capped = math.min(exp, maxDelay.inMilliseconds.toDouble());
    final jitter = (random ?? math.Random()).nextDouble() * 0.5 + 0.5;
    return Duration(milliseconds: (capped * jitter).round());
  }

  static Duration? parseRetryAfter(Response<dynamic>? response) {
    final value = response?.headers.value('retry-after');
    final seconds = value == null ? null : int.tryParse(value);
    return seconds == null ? null : Duration(seconds: seconds);
  }
}

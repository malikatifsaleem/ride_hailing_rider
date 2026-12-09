import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../retry_policy.dart';

typedef Sleep = Future<void> Function(Duration duration);

class RetryInterceptor extends Interceptor {
  RetryInterceptor({
    required Dio dio,
    this.policy = const RetryPolicy(),
    Sleep? sleep,
  })  : _dio = dio,
        _sleep = sleep ?? Future<void>.delayed;

  final Dio _dio;
  final RetryPolicy policy;
  final Sleep _sleep;

  static const attemptKey = 'retry_attempt';

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final options = err.requestOptions;
    final attempt = (options.extra[attemptKey] as int?) ?? 0;

    if (!policy.shouldRetry(err, attempt)) {
      return handler.next(err);
    }

    final delay = policy.delayFor(
      attempt,
      retryAfter: RetryPolicy.parseRetryAfter(err.response),
    );
    debugPrint(
      '[retry] ${options.method} ${options.path} '
      'attempt ${attempt + 1}/${policy.maxRetries} in ${delay.inMilliseconds}ms '
      '(${err.type.name} ${err.response?.statusCode ?? ''})',
    );
    await _sleep(delay);

    options.extra[attemptKey] = attempt + 1;
    try {
      final response = await _dio.fetch<dynamic>(options);
      return handler.resolve(response);
    } on DioException catch (e) {
      return handler.next(e);
    }
  }
}

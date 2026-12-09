import 'package:dio/dio.dart';

abstract interface class AccessTokenProvider {
  Future<String?> accessToken();

  Future<String?> refreshAccessToken();
}

class AuthInterceptor extends Interceptor {
  AuthInterceptor({required Dio dio, required AccessTokenProvider tokens})
      : _dio = dio,
        _tokens = tokens;

  final Dio _dio;
  final AccessTokenProvider _tokens;

  static const skipAuthKey = 'skip_auth';
  static const _retriedKey = 'auth_retried';

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (options.extra[skipAuthKey] != true) {
      final token = await _tokens.accessToken();
      if (token != null) options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final options = err.requestOptions;
    final isUnauthorized = err.response?.statusCode == 401;
    if (!isUnauthorized ||
        options.extra[skipAuthKey] == true ||
        options.extra[_retriedKey] == true) {
      return handler.next(err);
    }

    final token = await _tokens.refreshAccessToken();
    if (token == null) return handler.next(err);

    options
      ..headers['Authorization'] = 'Bearer $token'
      ..extra[_retriedKey] = true;
    try {
      handler.resolve(await _dio.fetch<dynamic>(options));
    } on DioException catch (e) {
      handler.next(e);
    }
  }
}

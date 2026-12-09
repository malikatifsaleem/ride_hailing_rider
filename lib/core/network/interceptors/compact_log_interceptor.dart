import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

class CompactLogInterceptor extends Interceptor {
  static const _startKey = 'log_start';

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.extra[_startKey] = DateTime.now();
    debugPrint('[http] → ${options.method} ${options.uri.path}');
    handler.next(options);
  }

  @override
  void onResponse(Response<dynamic> response, ResponseInterceptorHandler handler) {
    debugPrint('[http] ← ${response.statusCode} ${response.requestOptions.uri.path} ${_elapsed(response.requestOptions)}');
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    debugPrint('[http] ✗ ${err.response?.statusCode ?? err.type.name} '
        '${err.requestOptions.uri.path} ${_elapsed(err.requestOptions)}');
    handler.next(err);
  }

  String _elapsed(RequestOptions o) {
    final start = o.extra[_startKey];
    return start is DateTime ? '(${DateTime.now().difference(start).inMilliseconds}ms)' : '';
  }
}

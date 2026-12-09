import 'package:dio/dio.dart';

class DevHeadersInterceptor extends Interceptor {
  DevHeadersInterceptor(this._headers);

  final Map<String, String> Function() _headers;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.headers.addAll(_headers());
    handler.next(options);
  }
}

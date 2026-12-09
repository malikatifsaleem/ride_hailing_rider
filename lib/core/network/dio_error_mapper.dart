import 'package:dio/dio.dart';

import '../error/exceptions.dart';

AppException mapDioException(DioException e) {
  final inner = e.error;
  if (inner is AppException) return inner;

  switch (e.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.transformTimeout:
      return const RequestTimeoutException();
    case DioExceptionType.connectionError:
      return const NetworkException();
    case DioExceptionType.cancel:
      return const RequestCancelledException();
    case DioExceptionType.badCertificate:
      return const NetworkException('Secure connection could not be established');
    case DioExceptionType.badResponse:
      return _fromResponse(e.response);
    case DioExceptionType.unknown:
      // SocketException / HandshakeException etc. surface as `unknown`.
      final description = inner?.toString() ?? '';
      if (description.contains('SocketException') ||
          description.contains('Connection') ||
          description.contains('Network')) {
        return const NetworkException();
      }
      return BadResponseException(e.message ?? 'Unexpected network error');
  }
}

AppException _fromResponse(Response<dynamic>? response) {
  final status = response?.statusCode ?? 0;
  var code = 'HTTP_$status';
  var message = _defaultMessage(status);
  Map<String, Object?> details = const {};

  final data = response?.data;
  if (data is Map && data['error'] is Map) {
    final error = (data['error'] as Map).cast<String, Object?>();
    if (error['code'] is String) code = error['code']! as String;
    if (error['message'] is String) message = error['message']! as String;
    if (error['details'] is Map) {
      details = (error['details']! as Map).cast<String, Object?>();
    }
  }

  if (status == 401) return UnauthorizedException(message);
  return ServerException(
    statusCode: status,
    code: code,
    message: message,
    details: details,
  );
}

String _defaultMessage(int status) => switch (status) {
      400 => 'The request was invalid.',
      403 => 'You are not allowed to do that.',
      404 => 'Not found.',
      409 => 'That action conflicts with the current state.',
      429 => 'Too many requests. Please slow down.',
      >= 500 => 'Our servers are having trouble. Please try again shortly.',
      _ => 'Request failed ($status).',
    };

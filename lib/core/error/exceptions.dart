sealed class AppException implements Exception {
  const AppException(this.message);

  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

final class NetworkException extends AppException {
  const NetworkException([super.message = 'No internet connection']);
}

final class RequestTimeoutException extends AppException {
  const RequestTimeoutException([super.message = 'The request timed out']);
}

final class ServerException extends AppException {
  const ServerException({
    required this.statusCode,
    required this.code,
    required String message,
    this.details = const {},
  }) : super(message);

  final int statusCode;
  final String code;
  final Map<String, Object?> details;
}

final class UnauthorizedException extends AppException {
  const UnauthorizedException([super.message = 'Your session has expired']);
}

final class BadResponseException extends AppException {
  const BadResponseException(super.message);
}

final class RequestCancelledException extends AppException {
  const RequestCancelledException([super.message = 'Request cancelled']);
}

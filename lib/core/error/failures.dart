import 'package:equatable/equatable.dart';

import 'exceptions.dart';

sealed class Failure extends Equatable {
  const Failure(this.message, {this.code});

  final String message;

  final String? code;

  bool get isRetryable => false;

  @override
  List<Object?> get props => [runtimeType, message, code];
}

final class NetworkFailure extends Failure {
  const NetworkFailure([
    super.message = "You're offline. Check your connection and try again.",
  ]);

  @override
  bool get isRetryable => true;
}

final class TimeoutFailure extends Failure {
  const TimeoutFailure([
    super.message = 'The server is taking too long to respond. Please try again.',
  ]);

  @override
  bool get isRetryable => true;
}

final class ServerFailure extends Failure {
  const ServerFailure(super.message, {this.statusCode, super.code});

  final int? statusCode;

  @override
  bool get isRetryable => true;
}

final class UnauthorizedFailure extends Failure {
  const UnauthorizedFailure([
    super.message = 'Your session has expired. Please sign in again.',
  ]);
}

final class ValidationFailure extends Failure {
  const ValidationFailure(super.message, {super.code});
}

final class ConflictFailure extends Failure {
  const ConflictFailure(super.message, {super.code, this.details = const {}});

  final Map<String, Object?> details;

  @override
  List<Object?> get props => [...super.props, details];
}

final class NotFoundFailure extends Failure {
  const NotFoundFailure([super.message = 'We could not find what you were looking for.']);
}

final class UnexpectedResponseFailure extends Failure {
  const UnexpectedResponseFailure([
    super.message = 'We received an unexpected response. Please try again.',
  ]);

  @override
  bool get isRetryable => true;
}

final class UnknownFailure extends Failure {
  const UnknownFailure([super.message = 'Something went wrong. Please try again.']);

  @override
  bool get isRetryable => true;
}

abstract final class ErrorCodes {
  static const activeRideExists = 'ACTIVE_RIDE_EXISTS';
  static const rideAlreadyCompleted = 'RIDE_ALREADY_COMPLETED';
  static const rideInProgress = 'RIDE_IN_PROGRESS';
  static const rideNotCancellable = 'RIDE_NOT_CANCELLABLE';
  static const estimateExpired = 'ESTIMATE_EXPIRED';
  static const categoryUnavailable = 'CATEGORY_UNAVAILABLE';
  static const samePickupAndDestination = 'SAME_PICKUP_AND_DESTINATION';
  static const bookingInProgress = 'BOOKING_IN_PROGRESS';
}

Failure mapExceptionToFailure(Object error) {
  return switch (error) {
    NetworkException() => const NetworkFailure(),
    RequestTimeoutException() => const TimeoutFailure(),
    UnauthorizedException() => const UnauthorizedFailure(),
    BadResponseException() => const UnexpectedResponseFailure(),
    RequestCancelledException(:final message) => UnknownFailure(message),
    ServerException(:final statusCode, :final code, :final message, :final details) =>
      switch (statusCode) {
        404 => NotFoundFailure(message),
        409 => ConflictFailure(message, code: code, details: details),
        400 || 410 || 422 => ValidationFailure(message, code: code),
        401 || 403 => const UnauthorizedFailure(),
        _ => ServerFailure(
            statusCode >= 500
                ? 'Our servers are having trouble. Please try again shortly.'
                : message,
            statusCode: statusCode,
            code: code,
          ),
      },
    Failure() => error,
    // Type/format errors only arise from decoding payloads that violate the
    // contract, so they are reported as unexpected responses.
    TypeError() || FormatException() => const UnexpectedResponseFailure(),
    _ => const UnknownFailure(),
  };
}

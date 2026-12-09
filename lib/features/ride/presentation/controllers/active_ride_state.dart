import 'package:equatable/equatable.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/realtime/realtime_connection_status.dart';
import '../../domain/entities/ride.dart';

enum NoticeSeverity { info, warning, error }

class RideNotice extends Equatable {
  const RideNotice({required this.id, required this.message, this.severity = NoticeSeverity.info});

  final int id;
  final String message;
  final NoticeSeverity severity;

  @override
  List<Object?> get props => [id, message, severity];
}

class ActiveRideState extends Equatable {
  const ActiveRideState({
    this.ride,
    this.isBooking = false,
    this.bookingFailure,
    this.isCancelling = false,
    this.connection = RealtimeConnectionStatus.idle,
    this.isLocationStale = false,
    this.lastLocationAt,
    this.notice,
  });

  final Ride? ride;

  final bool isBooking;
  final Failure? bookingFailure;
  final bool isCancelling;
  final RealtimeConnectionStatus connection;

  final bool isLocationStale;
  final DateTime? lastLocationAt;
  final RideNotice? notice;

  bool get hasActiveRide => ride?.status.isActive ?? false;

  static const _unset = Object();

  ActiveRideState copyWith({
    Object? ride = _unset,
    bool? isBooking,
    Object? bookingFailure = _unset,
    bool? isCancelling,
    RealtimeConnectionStatus? connection,
    bool? isLocationStale,
    Object? lastLocationAt = _unset,
    Object? notice = _unset,
  }) {
    return ActiveRideState(
      ride: identical(ride, _unset) ? this.ride : ride as Ride?,
      isBooking: isBooking ?? this.isBooking,
      bookingFailure:
          identical(bookingFailure, _unset) ? this.bookingFailure : bookingFailure as Failure?,
      isCancelling: isCancelling ?? this.isCancelling,
      connection: connection ?? this.connection,
      isLocationStale: isLocationStale ?? this.isLocationStale,
      lastLocationAt:
          identical(lastLocationAt, _unset) ? this.lastLocationAt : lastLocationAt as DateTime?,
      notice: identical(notice, _unset) ? this.notice : notice as RideNotice?,
    );
  }

  @override
  List<Object?> get props => [
        ride,
        isBooking,
        bookingFailure,
        isCancelling,
        connection,
        isLocationStale,
        lastLocationAt,
        notice,
      ];
}

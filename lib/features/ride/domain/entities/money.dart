import 'package:equatable/equatable.dart';
import 'package:intl/intl.dart';

class Money extends Equatable implements Comparable<Money> {
  const Money(this.minorUnits, this.currency);

  final int minorUnits;
  final String currency;

  static const zero = Money(0, 'AED');

  bool get isZero => minorUnits == 0;

  Money operator +(Money other) {
    _assertSameCurrency(other);
    return Money(minorUnits + other.minorUnits, currency);
  }

  String format({bool compact = false}) {
    final whole = minorUnits % 100 == 0;
    return NumberFormat.currency(
      locale: 'en',
      name: currency,
      symbol: '$currency ',
      decimalDigits: compact && whole ? 0 : 2,
    ).format(minorUnits / 100);
  }

  void _assertSameCurrency(Money other) {
    if (other.currency != currency) {
      throw ArgumentError('Currency mismatch: $currency vs ${other.currency}');
    }
  }

  @override
  int compareTo(Money other) {
    _assertSameCurrency(other);
    return minorUnits.compareTo(other.minorUnits);
  }

  @override
  List<Object?> get props => [minorUnits, currency];

  @override
  String toString() => format();
}

class FareRange extends Equatable {
  const FareRange({required this.min, required this.max});

  final Money min;
  final Money max;

  String format() {
    if (min == max) return min.format(compact: true);
    final upper = NumberFormat.decimalPatternDigits(
      locale: 'en',
      decimalDigits: max.minorUnits % 100 == 0 ? 0 : 2,
    ).format(max.minorUnits / 100);
    return '${min.format(compact: true)}–$upper';
  }

  @override
  List<Object?> get props => [min, max];
}

class FareBreakdown extends Equatable {
  const FareBreakdown({
    required this.baseFare,
    required this.distanceFare,
    required this.timeFare,
    required this.surgeAmount,
    required this.minimumFareAdjustment,
    required this.bookingFee,
    required this.cancellationFee,
    required this.total,
    required this.surgeMultiplier,
    required this.distanceMeters,
    required this.duration,
  });

  final Money baseFare;
  final Money distanceFare;
  final Money timeFare;
  final Money surgeAmount;
  final Money minimumFareAdjustment;
  final Money bookingFee;
  final Money cancellationFee;
  final Money total;
  final double surgeMultiplier;
  final int distanceMeters;
  final Duration duration;

  @override
  List<Object?> get props => [
        baseFare,
        distanceFare,
        timeFare,
        surgeAmount,
        minimumFareAdjustment,
        bookingFee,
        cancellationFee,
        total,
        surgeMultiplier,
        distanceMeters,
        duration,
      ];
}

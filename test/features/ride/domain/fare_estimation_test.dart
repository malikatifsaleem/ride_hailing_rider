import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:ride_hailing_rider/core/error/failures.dart';
import 'package:ride_hailing_rider/core/geo/geo_point.dart';
import 'package:ride_hailing_rider/core/utils/result.dart';
import 'package:ride_hailing_rider/features/ride/domain/entities/fare_estimate.dart';
import 'package:ride_hailing_rider/features/ride/domain/entities/money.dart';
import 'package:ride_hailing_rider/features/ride/domain/usecases/ride_usecases.dart';
import 'package:ride_mock_backend/ride_mock_backend.dart' show CategorySpec, FareCalculator;

import '../../../helpers/fakes.dart';
import '../../../helpers/fixtures.dart';

void main() {
  setUpAll(() => registerFallbackValue(const GeoPoint(0, 0)));

  group('FareCalculator (server pricing rules)', () {
    const calculator = FareCalculator();
    final economy = CategorySpec.byName('economy')!;

    test('fare = base + distance + time + booking fee, rounded to 0.50', () {
      // 10 km, 20 min: 500 + 1800 + 600 = 2900, + 300 fee = 3200
      final fare = calculator.calculate(spec: economy, distanceMeters: 10000, durationSeconds: 1200);
      expect(fare.baseFare, 500);
      expect(fare.distanceFare, 1800);
      expect(fare.timeFare, 600);
      expect(fare.minimumFareAdjustment, 0);
      expect(fare.bookingFee, 300);
      expect(fare.total, 3200);
      expect(fare.total % 50, 0);
    });

    test('applies the minimum fare on very short trips', () {
      final fare = calculator.calculate(spec: economy, distanceMeters: 500, durationSeconds: 60);
      // metered: 500 + 90 + 30 = 620 → topped up to the 1200 minimum.
      expect(fare.minimumFareAdjustment, 1200 - 620);
      expect(fare.total, 1200 + 300);
    });

    test('surge multiplies the metered fare but not the booking fee', () {
      final normal = calculator.calculate(spec: economy, distanceMeters: 10000, durationSeconds: 1200);
      final surged = calculator.calculate(
        spec: economy,
        distanceMeters: 10000,
        durationSeconds: 1200,
        surgeMultiplier: 1.5,
      );
      expect(surged.surgeAmount, 1450); // 2900 * 0.5
      expect(surged.total, normal.total + 1450);
    });

    test('surge is driven by driver supply', () {
      expect(calculator.surgeFor(0), 1.0);
      expect(calculator.surgeFor(1), 1.5);
      expect(calculator.surgeFor(3), 1.2);
      expect(calculator.surgeFor(8), 1.0);
    });

    test('premium categories cost more for the same trip', () {
      final fares = [
        for (final spec in CategorySpec.all)
          calculator.calculate(spec: spec, distanceMeters: 15000, durationSeconds: 1800).total,
      ];
      expect(fares, orderedEquals([...fares]..sort()));
    });

    test('estimate range brackets the metered fare', () {
      final range = calculator.estimateRange(spec: economy, distanceMeters: 10000, durationSeconds: 1200);
      expect(range.min, lessThan(3200));
      expect(range.max, greaterThan(3200));
    });

    test('rejects invalid input', () {
      expect(
        () => calculator.calculate(spec: economy, distanceMeters: -1, durationSeconds: 10),
        throwsArgumentError,
      );
      expect(
        () => calculator.calculate(spec: economy, distanceMeters: 1, durationSeconds: 1, surgeMultiplier: 0.5),
        throwsArgumentError,
      );
    });
  });

  group('GetFareEstimate use case', () {
    late MockRideRepository repository;
    late GetFareEstimate getFareEstimate;

    setUp(() {
      repository = MockRideRepository();
      getFareEstimate = GetFareEstimate(repository);
    });

    test('rejects identical pickup and destination without calling the API', () async {
      final result = await getFareEstimate(pickup: pickupPlace, destination: pickupPlace);

      expect(result, isA<Err<FareEstimate>>());
      expect(result.failureOrNull?.code, ErrorCodes.samePickupAndDestination);
      verifyNever(() => repository.estimateFare(pickup: any(named: 'pickup'), destination: any(named: 'destination')));
    });

    test('orders available options first, then by price', () async {
      when(() => repository.estimateFare(pickup: any(named: 'pickup'), destination: any(named: 'destination')))
          .thenAnswer((_) async => Ok(estimate(options: [
                option(RideCategory.premium, min: 9000, max: 9900),
                option(RideCategory.xl, min: 7000, max: 8000, available: false),
                option(RideCategory.economy, min: 4000, max: 4600),
                option(RideCategory.comfort, min: 5200, max: 6000),
              ])));

      final result = await getFareEstimate(pickup: pickupPlace, destination: destinationPlace);

      expect(
        result.valueOrNull!.options.map((o) => o.category),
        [RideCategory.economy, RideCategory.comfort, RideCategory.premium, RideCategory.xl],
      );
    });

    test('propagates repository failures', () async {
      when(() => repository.estimateFare(pickup: any(named: 'pickup'), destination: any(named: 'destination')))
          .thenAnswer((_) async => const Err(NetworkFailure()));

      final result = await getFareEstimate(pickup: pickupPlace, destination: destinationPlace);

      expect(result.failureOrNull, isA<NetworkFailure>());
    });
  });

  group('Money / FareRange formatting', () {
    test('formats minor units without floating point drift', () {
      expect(const Money(1850, 'AED').format(), 'AED 18.50');
      expect(const Money(7100, 'AED').format(compact: true), 'AED 71');
      expect(const Money(10, 'AED') + const Money(20, 'AED'), const Money(30, 'AED'));
    });

    test('formats a range compactly', () {
      expect(FareRange(min: aed(1800), max: aed(2100)).format(), 'AED 18–21');
      expect(FareRange(min: aed(1850), max: aed(2150)).format(), 'AED 18.50–21.50');
    });

    test('refuses to mix currencies', () {
      expect(() => const Money(1, 'AED') + const Money(1, 'USD'), throwsArgumentError);
    });
  });
}

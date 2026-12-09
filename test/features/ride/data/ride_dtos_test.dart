import 'package:flutter_test/flutter_test.dart';
import 'package:ride_hailing_rider/core/error/exceptions.dart';
import 'package:ride_hailing_rider/features/ride/data/dtos/ride_dtos.dart';
import 'package:ride_hailing_rider/features/ride/data/dtos/ride_event_dto.dart';
import 'package:ride_hailing_rider/features/ride/domain/entities/fare_estimate.dart';
import 'package:ride_hailing_rider/features/ride/domain/entities/ride.dart';
import 'package:ride_hailing_rider/features/ride/domain/entities/ride_event.dart';
import 'package:ride_hailing_rider/features/ride/domain/entities/ride_status.dart';

import '../../../helpers/fixtures.dart';

Map<String, dynamic> rideJson({String status = 'driver_arriving', Object? driver = const {}}) => {
      'id': 'ride_1',
      'status': status,
      'version': 4,
      'category': 'economy',
      'paymentMethod': 'card',
      'pickup': {'lat': 25.1972, 'lng': 55.2744, 'name': 'Burj Khalifa', 'address': 'Downtown'},
      'destination': {'lat': 25.0805, 'lng': 55.1403, 'name': 'Marina', 'address': 'Dubai Marina'},
      'route': [
        {'lat': 25.1972, 'lng': 55.2744},
        {'lat': 25.0805, 'lng': 55.1403},
      ],
      'distanceMeters': 18000,
      'durationSeconds': 1800,
      'fareEstimate': {'minAmount': 4000, 'maxAmount': 4600, 'currency': 'AED'},
      'driver': driver == const {}
          ? {
              'id': 'drv_1',
              'name': 'Ahmed K.',
              'rating': 4.9,
              'phone': '+971500000001',
              'photoUrl': null,
              'vehicle': {'make': 'Toyota', 'model': 'Camry', 'color': 'White', 'plate': 'A 12345'},
            }
          : driver,
      'driverLocation': {'lat': 25.2, 'lng': 55.28, 'heading': 90},
      'etaSeconds': 240,
      'finalFare': null,
      'cancellation': null,
      'createdAt': '2026-01-01T12:00:00.000Z',
      'updatedAt': '2026-01-01T12:01:00.000Z',
    };

void main() {
  group('RideDto', () {
    test('parses a complete ride payload', () {
      final ride = RideDto.fromJson(rideJson()).toDomain();

      expect(ride.status, RideStatus.driverArriving);
      expect(ride.version, 4);
      expect(ride.paymentMethod, PaymentMethod.card);
      expect(ride.pickup.name, 'Burj Khalifa');
      expect(ride.driver!.vehicle.plate, 'A 12345');
      expect(ride.driverLocation!.heading, 90);
      expect(ride.eta, const Duration(minutes: 4));
      expect(ride.fareEstimate.min, aed(4000));
    });

    test('rejects an unknown status', () {
      expect(() => RideDto.fromJson(rideJson(status: 'teleporting')).toDomain(),
          throwsA(isA<BadResponseException>()));
    });

    test('rejects a wrongly typed field', () {
      expect(() => RideDto.fromJson(rideJson(driver: 'n/a')).toDomain(), throwsA(isA<BadResponseException>()));
      expect(() => RideDto.fromJson({...rideJson(), 'version': '4'}).toDomain(),
          throwsA(isA<BadResponseException>()));
    });

    test('rejects the malformed payload produced by the mock scenario', () {
      expect(() => RideDto.fromJson({'id': null, 'status': 7, 'driver': 'n/a'}).toDomain(),
          throwsA(isA<BadResponseException>()));
    });
  });

  group('FareEstimateDto', () {
    test('skips categories unknown to this app version', () {
      final estimate = FareEstimateDto.fromJson({
        'estimateId': 'est_1',
        'expiresAt': '2026-01-01T12:05:00.000Z',
        'distanceMeters': 18000,
        'durationSeconds': 1800,
        'currency': 'AED',
        'route': [
          {'lat': 25.1, 'lng': 55.2},
        ],
        'options': [
          {
            'category': 'economy',
            'displayName': 'Economy',
            'capacity': 4,
            'available': true,
            'surgeMultiplier': 1.2,
            'pickupEtaSeconds': 180,
            'fare': {'minAmount': 4000, 'maxAmount': 4600, 'currency': 'AED'},
          },
          {
            'category': 'hoverboard',
            'displayName': 'Hoverboard',
            'capacity': 1,
            'available': true,
            'fare': {'minAmount': 1, 'maxAmount': 2, 'currency': 'AED'},
          },
        ],
      }).toDomain();

      expect(estimate.options.map((o) => o.category), [RideCategory.economy]);
      expect(estimate.options.single.pickupEta, const Duration(minutes: 3));
      expect(estimate.options.single.hasSurge, isTrue);
    });

    test('rejects an inverted fare range', () {
      expect(
        () => MoneyDto.rangeFromJson({'minAmount': 500, 'maxAmount': 100, 'currency': 'AED'}),
        throwsA(isA<BadResponseException>()),
      );
    });
  });

  group('RideEventDto', () {
    Map<String, dynamic> envelope(String type, Map<String, dynamic> data) => {
          'id': 'evt_1',
          'rideId': 'ride_1',
          'type': type,
          'version': 5,
          'occurredAt': '2026-01-01T12:00:00.000Z',
          'data': data,
        };

    test('maps known event types', () {
      expect(RideEventDto.fromJson(envelope('ride.status_changed', {'status': 'in_progress'})).toDomain(),
          isA<RideStatusChangedEvent>().having((e) => e.status, 'status', RideStatus.inProgress));
      expect(
        RideEventDto.fromJson(envelope('driver.location', {
          'location': {'lat': 25.2, 'lng': 55.3, 'heading': 10},
          'etaSeconds': 60,
        })).toDomain(),
        isA<DriverLocationUpdatedEvent>().having((e) => e.eta, 'eta', const Duration(minutes: 1)),
      );
      expect(RideEventDto.fromJson(envelope('ride.snapshot', {'ride': rideJson()})).toDomain(),
          isA<RideSnapshotEvent>().having((e) => e.version, 'version', 4));
    });

    test('ignores unknown event types for forward compatibility', () {
      expect(RideEventDto.fromJson(envelope('driver.sneezed', {})).toDomain(), isNull);
    });
  });
}

import 'package:flutter/foundation.dart';

import '../../../../core/realtime/realtime_client.dart';
import '../../domain/entities/ride_event.dart';
import '../dtos/ride_event_dto.dart';

class RideRealtimeDataSource {
  RideRealtimeDataSource(this._client);

  final RealtimeClient _client;

  Stream<RealtimeConnectionStatus> get status => _client.statusChanges;

  Stream<RideEvent> watchRide(String rideId) async* {
    await for (final raw in _client.events(rideId)) {
      try {
        final event = RideEventDto.fromJson(raw).toDomain();
        if (event != null) {
          yield event;
        } else {
          debugPrint('[realtime] ignoring unknown event type ${raw['type']}');
        }
      } catch (e) {
        debugPrint('[realtime] dropping malformed event: $e');
      }
    }
  }

  Future<void> reconnect({bool force = false}) => _client.reconnectNow(force: force);
}

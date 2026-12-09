import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/geo/geo_point.dart';
import '../domain/entities/place.dart';

class RecentPlacesStore {
  RecentPlacesStore(this._prefs);

  final SharedPreferences _prefs;
  static const _key = 'recent_places.v1';
  static const maxItems = 5;

  List<Place> read() {
    final raw = _prefs.getString(_key);
    if (raw == null) return const [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return [
        for (final item in list.cast<Map<String, dynamic>>())
          Place(
            id: item['id'] as String,
            name: item['name'] as String,
            address: item['address'] as String,
            location: GeoPoint(
              (item['lat'] as num).toDouble(),
              (item['lng'] as num).toDouble(),
            ),
          ),
      ];
    } catch (_) {
      _prefs.remove(_key); // Self-heal corrupt data.
      return const [];
    }
  }

  Future<void> add(Place place) async {
    final updated = [place, ...read().where((p) => p.id != place.id)].take(maxItems);
    await _prefs.setString(
      _key,
      jsonEncode([
        for (final p in updated)
          {
            'id': p.id,
            'name': p.name,
            'address': p.address,
            'lat': p.location.lat,
            'lng': p.location.lng,
          },
      ]),
    );
  }
}

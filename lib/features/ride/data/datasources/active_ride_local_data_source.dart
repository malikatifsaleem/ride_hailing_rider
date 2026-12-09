import 'package:shared_preferences/shared_preferences.dart';

class ActiveRideLocalDataSource {
  ActiveRideLocalDataSource(this._prefs);

  final SharedPreferences _prefs;
  static const _key = 'active_ride_id.v1';

  String? read() => _prefs.getString(_key);

  Future<void> save(String rideId) => _prefs.setString(_key, rideId);

  Future<void> clear() => _prefs.remove(_key);
}

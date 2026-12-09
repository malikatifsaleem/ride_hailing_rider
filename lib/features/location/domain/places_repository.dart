import '../../../core/utils/result.dart';
import 'entities/place.dart';

abstract interface class PlacesRepository {
  Future<Result<List<Place>>> search(String query);

  Future<Result<Place>> currentLocation();

  Future<List<Place>> recentPlaces();
  Future<void> addRecent(Place place);
}

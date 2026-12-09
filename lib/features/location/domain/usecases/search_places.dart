import '../../../../core/utils/result.dart';
import '../entities/place.dart';
import '../places_repository.dart';

class SearchPlaces {
  const SearchPlaces(this._repository);

  final PlacesRepository _repository;

  static const maxQueryLength = 80;

  Future<Result<List<Place>>> call(String query) {
    var normalized = query.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (normalized.length > maxQueryLength) {
      normalized = normalized.substring(0, maxQueryLength);
    }
    return _repository.search(normalized);
  }
}

import '../../../core/utils/result.dart';
import '../domain/entities/place.dart';
import '../domain/places_repository.dart';
import 'places_catalog.dart';
import 'recent_places_store.dart';

class PlacesRepositoryImpl implements PlacesRepository {
  PlacesRepositoryImpl({
    required RecentPlacesStore recents,
    this.latency = const Duration(milliseconds: 180),
  }) : _recents = recents;

  final RecentPlacesStore _recents;
  final Duration latency;

  @override
  Future<Result<List<Place>>> search(String query) => guardResult(() async {
        await Future<void>.delayed(latency);
        if (query.isEmpty) return PlacesCatalog.all.take(8).toList();
        final q = query.toLowerCase();
        final terms = q.split(' ');
        final matches = PlacesCatalog.all.where((p) {
          final haystack = '${p.name} ${p.address}'.toLowerCase();
          return terms.every(haystack.contains);
        }).toList()
          ..sort((a, b) {
            final aStarts = a.name.toLowerCase().startsWith(q) ? 0 : 1;
            final bStarts = b.name.toLowerCase().startsWith(q) ? 0 : 1;
            return aStarts.compareTo(bStarts);
          });
        return matches;
      });

  @override
  Future<Result<Place>> currentLocation() async {
    // A production build would use the platform location service here.
    return const Ok(PlacesCatalog.currentLocation);
  }

  @override
  Future<List<Place>> recentPlaces() async => _recents.read();

  @override
  Future<void> addRecent(Place place) async {
    if (place.id == PlacesCatalog.currentLocation.id) return;
    await _recents.add(place);
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/core_providers.dart';
import 'data/places_repository_impl.dart';
import 'data/recent_places_store.dart';
import 'domain/places_repository.dart';
import 'domain/usecases/search_places.dart';

final placesRepositoryProvider = Provider<PlacesRepository>(
  (ref) => PlacesRepositoryImpl(
    recents: RecentPlacesStore(ref.watch(sharedPreferencesProvider)),
  ),
);

final searchPlacesProvider = Provider<SearchPlaces>(
  (ref) => SearchPlaces(ref.watch(placesRepositoryProvider)),
);

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/result.dart';
import '../../domain/entities/place.dart';
import '../../location_providers.dart';

class PlaceSearchController extends AsyncNotifier<List<Place>> {
  Timer? _debounce;
  String _query = '';

  static const debounce = Duration(milliseconds: 300);

  String get query => _query;

  @override
  Future<List<Place>> build() {
    ref.onDispose(() => _debounce?.cancel());
    return _search('');
  }

  void updateQuery(String query) {
    _query = query;
    _debounce?.cancel();
    _debounce = Timer(debounce, () => _run(query));
  }

  Future<void> retry() => _run(_query);

  Future<void> _run(String query) async {
    // Keep the current results visible while searching (no flicker);
    // only show a loading state when there is nothing to show yet.
    if (!state.hasValue) state = const AsyncLoading<List<Place>>();
    final next = await AsyncValue.guard(() => _search(query));
    if (!ref.mounted || query != _query) return;
    state = next;
  }

  Future<List<Place>> _search(String query) async {
    final result = await ref.read(searchPlacesProvider)(query);
    return switch (result) {
      Ok(:final value) => value,
      Err(:final failure) => throw failure,
    };
  }
}

final placeSearchControllerProvider =
    AsyncNotifierProvider.autoDispose<PlaceSearchController, List<Place>>(
  PlaceSearchController.new,
);

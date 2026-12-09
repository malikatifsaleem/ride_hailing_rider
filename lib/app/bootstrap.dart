import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/di/core_providers.dart';
import '../features/auth/auth_providers.dart';
import 'app.dart';

List<Override> appOverrides(SharedPreferences prefs) => [
      sharedPreferencesProvider.overrideWithValue(prefs),
      accessTokenSourceProvider.overrideWith((ref) => ref.watch(authRepositoryImplProvider)),
    ];

Future<void> bootstrap() async {
  await runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    FlutterError.onError = (details) {
      FlutterError.presentError(details);
      // Hook for crash reporting (Crashlytics/Sentry) in production.
    };

    final prefs = await SharedPreferences.getInstance();

    runApp(ProviderScope(
      // Retries are handled explicitly by the network layer and controllers.
      retry: (_, _) => null,
      overrides: appOverrides(prefs),
      child: const RiderApp(),
    ));
  }, (error, stack) {
    debugPrint('Uncaught error: $error\n$stack');
  });
}

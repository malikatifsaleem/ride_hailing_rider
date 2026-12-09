import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/app_theme.dart';
import 'ride_flow_coordinator.dart';
import 'router/app_router.dart';

class RiderApp extends ConsumerWidget {
  const RiderApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'Ryde',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      routerConfig: ref.watch(appRouterProvider),
      scaffoldMessengerKey: scaffoldMessengerKey,
      builder: (context, child) => RideFlowCoordinator(child: child ?? const SizedBox.shrink()),
    );
  }
}

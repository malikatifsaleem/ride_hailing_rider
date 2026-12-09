import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/error/failures.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/state_views.dart';
import 'app_startup.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  final _minimumDisplay = Future<void>.delayed(const Duration(milliseconds: 900));

  @override
  Widget build(BuildContext context) {
    ref.listen(appStartupProvider, (_, next) async {
      final route = next.value;
      if (route == null) return;
      await _minimumDisplay;
      if (context.mounted) context.go(route);
    });
    final startup = ref.watch(appStartupProvider);
    final error = startup.error;

    return Scaffold(
      backgroundColor: AppColors.ink,
      body: error != null && !startup.isLoading
          ? ColoredBox(
              color: AppColors.surface,
              child: ErrorView(
                title: "We couldn't start the app",
                message: error is Failure ? error.message : 'Please try again.',
                onRetry: () => ref.invalidate(appStartupProvider),
              ),
            )
          : const _Brand(),
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(AppRadius.xl),
            ),
            child: const Icon(Icons.local_taxi_rounded, color: Colors.white, size: 48),
          ),
          const SizedBox(height: AppSpacing.lg),
          const Text(
            'Ryde',
            style: TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -0.5),
          ),
          const SizedBox(height: AppSpacing.xs),
          const Text('Get there, together.', style: TextStyle(color: Colors.white70)),
          const SizedBox(height: AppSpacing.xxxl),
          const SizedBox.square(
            dimension: 24,
            child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
          ),
        ],
      ),
    );
  }
}

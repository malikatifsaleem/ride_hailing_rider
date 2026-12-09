import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ride_mock_backend/ride_mock_backend.dart';

import '../../../core/config/app_config.dart';
import '../../../core/di/core_providers.dart';
import '../../../core/mock/dev_settings.dart';
import '../../../core/theme/app_tokens.dart';

class DevMenuButton extends ConsumerWidget {
  const DevMenuButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(appConfigProvider).enableDevTools) return const SizedBox.shrink();
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Material(
          color: AppColors.surface,
          shape: const CircleBorder(),
          elevation: 3,
          child: IconButton(
            key: const ValueKey('dev-menu-button'),
            tooltip: 'Developer menu',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (_) => const DevMenuSheet(),
            ),
          ),
        ),
      ),
    );
  }
}

class DevMenuSheet extends ConsumerStatefulWidget {
  const DevMenuSheet({super.key});

  @override
  ConsumerState<DevMenuSheet> createState() => _DevMenuSheetState();
}

class _DevMenuSheetState extends ConsumerState<DevMenuSheet> {
  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(devSettingsProvider);
    final simulator = ref.watch(networkSimulatorProvider);
    final config = ref.watch(appConfigProvider);
    final inAppMock = AppConfig.kUseMockBackend && config.useMockBackend;
    final text = Theme.of(context).textTheme;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (context, scrollController) => ListView(
        controller: scrollController,
        padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.xl),
        children: [
          Text('Developer menu', style: text.titleLarge),
          Text(
            'Environment: ${config.environment.name} · '
            '${inAppMock ? 'in-app mock backend' : config.apiBaseUrl}',
            style: text.bodySmall?.copyWith(color: AppColors.inkMuted),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text('Scenario (applies to the next booking)', style: text.labelLarge),
          RadioGroup<MockScenario>(
            groupValue: settings.scenario,
            onChanged: (value) {
              if (value != null) ref.read(devSettingsProvider.notifier).setScenario(value);
            },
            child: Column(
              children: [
                for (final scenario in MockScenario.values)
                  RadioListTile<MockScenario>(
                    key: ValueKey('scenario-${scenario.wireName}'),
                    contentPadding: EdgeInsets.zero,
                    value: scenario,
                    title: Text(scenario.label),
                    subtitle: Text(scenario.description),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text('Simulation speed', style: text.labelLarge),
          const SizedBox(height: AppSpacing.sm),
          SegmentedButton<double>(
            segments: const [
              ButtonSegment(value: 1, label: Text('1x')),
              ButtonSegment(value: 2, label: Text('2x')),
              ButtonSegment(value: 4, label: Text('4x')),
            ],
            selected: {settings.simulationSpeed},
            onSelectionChanged: (s) => ref.read(devSettingsProvider.notifier).setSpeed(s.first),
          ),
          if (inAppMock) ...[
            const SizedBox(height: AppSpacing.lg),
            Text('Network', style: text.labelLarge),
            SwitchListTile(
              key: const ValueKey('offline-switch'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Offline mode'),
              subtitle: const Text('Drops HTTP requests and the realtime socket'),
              value: simulator.offline,
              onChanged: (v) => setState(() => simulator.offline = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Slow network'),
              subtitle: const Text('Responses exceed the receive timeout'),
              value: simulator.slow,
              onChanged: (v) => setState(() => simulator.slow = v),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.key_off_rounded),
              title: const Text('Expire access token'),
              subtitle: const Text('Next request gets 401 and refreshes transparently'),
              onTap: () {
                ref.read(mockBackendProvider).expireAccessTokens();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Access tokens expired')),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

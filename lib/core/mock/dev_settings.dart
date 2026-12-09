import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ride_mock_backend/ride_mock_backend.dart';

class DevSettings {
  const DevSettings({
    this.scenario = MockScenario.happyPath,
    this.simulationSpeed = 1.0,
  });

  final MockScenario scenario;
  final double simulationSpeed;

  Map<String, String> get headers => {
        MockScenario.header: scenario.wireName,
        MockScenario.speedHeader: simulationSpeed.toString(),
      };

  DevSettings copyWith({MockScenario? scenario, double? simulationSpeed}) => DevSettings(
        scenario: scenario ?? this.scenario,
        simulationSpeed: simulationSpeed ?? this.simulationSpeed,
      );
}

class DevSettingsController extends Notifier<DevSettings> {
  @override
  DevSettings build() => const DevSettings();

  void setScenario(MockScenario scenario) => state = state.copyWith(scenario: scenario);

  void setSpeed(double speed) => state = state.copyWith(simulationSpeed: speed);
}

final devSettingsProvider =
    NotifierProvider<DevSettingsController, DevSettings>(DevSettingsController.new);

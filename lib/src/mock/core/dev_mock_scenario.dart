import 'package:devscope/src/mock/core/dev_mock_duration.dart';
import 'package:devscope/src/mock/core/dev_mock_response.dart';
import 'package:devscope/src/mock/core/dev_mock_yaml.dart';

/// A named preset testers pick: starting state, forced responses, and an
/// optional delay or fault for every response. One per file under
/// `scenarios/`.
final class DevMockScenario {
  /// A scenario [id] (its file name without extension).
  DevMockScenario({
    required this.id,
    String? name,
    this.file = '',
    this.description,
    Map<String, Object?> state = const {},
    Map<String, String> force = const {},
    this.delay,
    this.fault,
  }) : name = name ?? id,
       state = Map.unmodifiable(state),
       force = Map.unmodifiable(force);

  /// How the scenario is chosen (`mpin_locked`): its file name.
  final String id;

  /// What testers read (`M-Pin locked`).
  final String name;

  /// The file it was read from; empty when built in code.
  final String file;

  /// What the scenario sets up.
  final String? description;

  /// State values set when the scenario starts.
  final Map<String, Object?> state;

  /// Forced responses: endpoint id or `METHOD /path` to response name.
  final Map<String, String> force;

  /// A delay for every response, over their own.
  final DevMockDelay? delay;

  /// A fault for every request it covers.
  final DevMockFault? fault;

  /// The scenario as written in a file.
  Map<String, Object?> toJson() => {
    'name': name,
    if (description != null) 'description': description,
    if (state.isNotEmpty) 'state': state,
    if (force.isNotEmpty) 'force': force,
    if (delay != null) 'delay': delay!.toJson(),
    if (fault != null) 'fault': fault!.name,
  };

  /// The scenario as YAML.
  String toYaml() => DevMockYaml.encode(toJson());

  @override
  String toString() => 'DevMockScenario($id)';
}

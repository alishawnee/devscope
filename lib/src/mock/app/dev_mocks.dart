import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/kit/debug_kit.dart';
import 'package:devscope/src/mock/app/dev_mock_config.dart';
import 'package:devscope/src/mock/app/dev_mock_interceptor.dart';
import 'package:devscope/src/mock/app/dev_mock_source.dart';
import 'package:devscope/src/mock/core/dev_mock_engine.dart';
import 'package:devscope/src/mock/core/dev_mock_issue.dart';
import 'package:devscope/src/mock/core/dev_mock_manifest.dart';
import 'package:devscope/src/mock/core/dev_mock_privacy_check.dart';
import 'package:devscope/src/mock/core/dev_mock_request.dart';
import 'package:devscope/src/mock/core/dev_mock_result.dart';
import 'package:devscope/src/mock/core/dev_mock_scenario.dart';
import 'package:devscope/src/mock/core/dev_mock_set.dart';
import 'package:devscope/src/modules/configured_debug_modules.dart';
import 'package:devscope/src/platform/debug_platform.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';
import 'package:devscope/src/shared/debug_build_safe_notifier.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
// Prefixed: Flutter's foundation exports `internal` only in recent
// versions, and the floor is 3.44.
import 'package:meta/meta.dart' as meta;

/// Where [DevMocks] stands with reading its source.
enum DevMocksLoadState {
  /// Not configured.
  idle,

  /// Reading the source.
  loading,

  /// Read; [DevMocks.issues] lists what was wrong in it, if anything.
  ready,

  /// The source could not be read ([DevMocks.loadError]).
  failed,
}

/// The app's mocks in the app: reads a mocks folder from a [DevMockSource]
/// and answers the app's requests from it, through [DevMockInterceptor].
///
/// Set by `DevScopeConfig.mocks`, or without the panel:
///
/// ```dart
/// if (DebugKit.isEnabled) {
///   DevMocks.instance.configure(
///     const DevMockConfig(source: DevMockSource.generated(devGeneratedMocks)),
///   );
///   dio.interceptors.add(DevMocks.dioInterceptor());
/// }
/// ```
///
/// The Mocks tool drives it: [setEnabled], [activateScenario],
/// [forceResponse], [resetState]. App code and tests may too (for example
/// a quick action that starts a scenario).
///
/// Debug-only: when the kit is off (always in release builds) every call
/// does nothing and no request is mocked. It notifies its listeners after
/// every change, a mocked request included.
class DevMocks extends ChangeNotifier with DebugBuildSafeNotifier {
  DevMocks._({this._clock, this._random, this._selectionFile});

  /// Mocks of their own, for a test: [clock] and [random] make templates
  /// and random delays repeatable; [selectionFile] is where
  /// `DevMockConfig.persistSelection` keeps the choices. Apps use
  /// [instance].
  @visibleForTesting
  DevMocks.forTest({
    DateTime Function()? clock,
    Random? random,
    DebugTextFile? selectionFile,
  }) : this._(clock: clock, random: random, selectionFile: selectionFile);

  /// The app's mocks.
  static final DevMocks instance = DevMocks._();

  /// An interceptor serving [instance] (or [mocks]), for an app that wires
  /// its `Dio` by hand; `DevScope.dioInterceptors()` always holds one. It
  /// passes requests on until mocks are configured and switched on, so it
  /// can be added before [configure]. A plain pass-through interceptor
  /// when the kit is off.
  static Interceptor dioInterceptor({DevMocks? mocks}) =>
      DebugKit.isEnabled ? DevMockInterceptor(mocks: mocks) : Interceptor();

  /// The name of the file the choices are kept in, with
  /// `DevMockConfig.persistSelection`.
  static const String selectionFileName = 'devscope_mocks.json';

  final DateTime Function()? _clock;
  final Random? _random;
  DebugTextFile? _selectionFile;

  DevMockConfig? _config;
  DevMockSource? _source;
  DevMockEngine? _engine;
  Future<void>? _loading;
  int _generation = 0;

  /// Whether the initial scenario and the kept choices are on the engine: a
  /// reload that overtakes the first read applies them itself.
  bool _hasStartingChoices = false;
  DevMocksLoadState _loadState = DevMocksLoadState.idle;
  String? _loadError;
  final ValueNotifier<bool> _enabled = ValueNotifier(false);

  /// The switch as last set before the mocks were read: newer than the kept
  /// choice, so it wins over it.
  bool? _enabledBeforeRead;

  /// The configuration, or null before [configure].
  DevMockConfig? get config => _config;

  /// Whether mocks are configured (and the kit is on).
  bool get isConfigured =>
      DebugKit.isEnabled && DebugKitRuntime.isEnabled && _config != null;

  /// The master switch: whether mocks answer requests (once read).
  ValueListenable<bool> get enabled => _enabled;

  /// The master switch's value.
  bool get isEnabled => _enabled.value;

  /// Whether requests are mocked now: configured, switched on, read, and
  /// the Mocks tool not hidden (`DevScopeConfig.hiddenModuleIds`).
  bool get isActive =>
      isConfigured &&
      _enabled.value &&
      _engine != null &&
      !DebugKitRuntime.isHidden(DebugBuiltInModuleIds.mocks);

  /// Whether no request may leave the device: the mocks are switched on
  /// with `unmatched: error`. Known before the files are read only from
  /// [DevMockConfig.unmatched].
  @meta.internal
  bool get keepsRequestsOnDevice =>
      isConfigured &&
      _enabled.value &&
      !DebugKitRuntime.isHidden(DebugBuiltInModuleIds.mocks) &&
      (_engine?.unmatched ?? _config?.unmatched)?.kind ==
          DevMockUnmatchedKind.error;

  /// Where reading the source stands.
  DevMocksLoadState get loadState => _loadState;

  /// Why the source could not be read (masked), or null.
  String? get loadError => _loadError;

  /// The source the mocks were read from, or null.
  DevMockSource? get source => _source;

  /// Completes when the source is read (at once when it is).
  Future<void> get ready => _loading ?? Future<void>.value();

  /// The engine answering requests; null until the source is read. The
  /// kit's own (the interceptor, the Mocks tool): control the mocks with
  /// this class's methods instead.
  @meta.internal
  DevMockEngine? get engine => _engine;

  /// The mocks read, read-only; null until the source is read. Its models
  /// (`DevMockManifest`, `DevMockEndpoint`, `DevMockResponse`…) are exported
  /// by `package:devscope/dev_mocks.dart`.
  DevMockSet? get mockSet => _engine?.mockSet;

  /// What was wrong in the mocks (errors, warnings, privacy findings).
  List<DevMockIssue> get issues => _engine?.issues ?? const [];

  /// The active scenario, or null.
  DevMockScenario? get activeScenario => _engine?.activeScenario;

  /// The state values (`state:` keys of the endpoints).
  Map<String, Object?> get state => _engine?.state ?? const {};

  /// The last requests the mocks saw (unmasked: mask before showing).
  List<DevMockEvent> get recentEvents => _engine?.recentEvents ?? const [];

  /// Starts serving [config]: reads its source (see [ready]) and sets the
  /// switch to `enabledByDefault` (or the kept choice, with
  /// `persistSelection`). Configuring again starts over, with fresh state.
  Future<void> configure(DevMockConfig config) {
    // The constant first: a release build drops everything below.
    if (!DebugKit.isEnabled || !DebugKitRuntime.isEnabled) {
      return Future<void>.value();
    }
    final wasConfigured = _config != null;
    _detachEngine();
    _hasStartingChoices = false;
    _config = config;
    _enabled.value = config.enabledByDefault;
    _enabledBeforeRead = null;
    if (!wasConfigured) {
      // The Mocks tile shows only when mocks are configured.
      DebugPanelModules.rebuildOnNextRead();
    }
    return _read(config.source);
  }

  /// Reads the mocks again from [source] (the configured one when null),
  /// keeping state, scenario and forced responses that still exist.
  Future<void> reload([DevMockSource? source]) {
    final config = _config;
    if (!DebugKit.isEnabled || !DebugKitRuntime.isEnabled || config == null) {
      return Future<void>.value();
    }
    return _read(source ?? _source ?? config.source);
  }

  Future<void> _read(DevMockSource source) {
    final generation = ++_generation;
    _source = source;
    _loadState = DevMocksLoadState.loading;
    _loadError = null;
    notifyListenersSafely();
    final loading = _readNow(source, generation);
    _loading = loading;
    return loading;
  }

  Future<void> _readNow(DevMockSource source, int generation) async {
    try {
      final files = await source.read();
      if (generation != _generation) return;
      final config = _config!;
      final set = DevMockSet.load(
        files,
        privacyCheck: config.checksPrivacy
            ? DevMockPrivacyCheck(
                extraPhonePatterns: SensitiveDataRedactor.phonePatterns,
              )
            : null,
      );
      final engine = _engine;
      if (engine == null || !_hasStartingChoices) {
        _detachEngine();
        _engine = DevMockEngine(
          set,
          clock: _clock,
          random: _random,
          unmatched: config.unmatched,
        )..addListener(_onEngineChanged);
        await _applyStartingChoices(config, generation);
        if (generation != _generation) return;
        _hasStartingChoices = true;
        if (_enabledBeforeRead case final isEnabled?) {
          _enabledBeforeRead = null;
          _enabled.value = isEnabled;
          _saveSelection();
        }
      } else {
        engine.load(set);
      }
      _loadState = DevMocksLoadState.ready;
    } catch (error, stackTrace) {
      if (generation != _generation) return;
      _loadState = DevMocksLoadState.failed;
      _loadError = SensitiveDataRedactor.standard.redactText('$error');
      _report('could not read ${source.description}', error, stackTrace);
    } finally {
      if (generation == _generation) {
        _loading = null;
        notifyListenersSafely();
      }
    }
  }

  /// The initial scenario, then the kept choices (they win).
  Future<void> _applyStartingChoices(
    DevMockConfig config,
    int generation,
  ) async {
    final engine = _engine!;
    if (config.initialScenario case final scenario?) {
      _tryActivate(engine, scenario);
    }
    if (!config.persistSelection) return;
    final text = await _selection.read().catchError((Object _) => null);
    // Configured again meanwhile: these choices are the old one's.
    if (text == null || generation != _generation) return;
    try {
      final saved = jsonDecode(text);
      if (saved is! Map<String, Object?>) return;
      if (saved['enabled'] case final bool isEnabled) {
        _enabled.value = isEnabled;
      }
      if (saved['scenario'] case final String scenario) {
        _tryActivate(engine, scenario);
      }
      if (saved['forced'] case final Map<String, Object?> forced) {
        for (final MapEntry(:key, :value) in forced.entries) {
          if (value is! String) continue;
          try {
            engine.forceResponse(key, value);
          } on ArgumentError {
            // The mocks changed since: the choice is dropped.
          }
        }
      }
    } on FormatException {
      // A damaged file: start from the configuration.
    }
  }

  void _tryActivate(DevMockEngine engine, String scenario) {
    try {
      engine.activateScenario(scenario);
    } on ArgumentError catch (error, stackTrace) {
      _report('no scenario $scenario', error, stackTrace);
    }
  }

  DebugTextFile get _selection =>
      _selectionFile ??= DebugTextFile(selectionFileName);

  void _detachEngine() {
    _engine
      ?..removeListener(_onEngineChanged)
      ..dispose();
    _engine = null;
  }

  void _onEngineChanged() => notifyListenersAfterBurst();

  /// Turns the mocks on or off; requests already waiting finish as they
  /// started.
  void setEnabled(bool isEnabled) {
    if (!DebugKitRuntime.isEnabled || _config == null) return;
    if (_loadState != DevMocksLoadState.ready) _enabledBeforeRead = isEnabled;
    if (_enabled.value == isEnabled) return;
    _enabled.value = isEnabled;
    _saveSelection();
    notifyListenersSafely();
  }

  /// Turns the mocks on.
  void enable() => setEnabled(true);

  /// Turns the mocks off: every request goes to the real API.
  void disable() => setEnabled(false);

  /// Starts the scenario [idOrName] (state reset to it); null stops the
  /// scenario. Throws an [ArgumentError] for an unknown scenario.
  void activateScenario(String? idOrName) {
    final engine = _engine;
    if (!DebugKitRuntime.isEnabled || engine == null) return;
    engine.activateScenario(idOrName);
    _saveSelection();
  }

  /// Forces [endpoint] (its id, or `METHOD /path`) to answer with the
  /// response [responseName]; null lets its `when` rules pick again.
  /// Throws an [ArgumentError] for an unknown endpoint or response.
  void forceResponse(String endpoint, String? responseName) {
    final engine = _engine;
    if (!DebugKitRuntime.isEnabled || engine == null) return;
    engine.forceResponse(endpoint, responseName);
    _saveSelection();
  }

  /// The response forced for [endpointId] (by [forceResponse] or the
  /// scenario), or null.
  String? forcedResponseFor(String endpointId) =>
      _engine?.forcedResponseFor(endpointId);

  /// Responses forced with [forceResponse] (not the scenario's).
  Map<String, String> get forcedResponses =>
      _engine?.forcedResponses ?? const {};

  /// Drops every [forceResponse] force.
  void clearForcedResponses() {
    final engine = _engine;
    if (!DebugKitRuntime.isEnabled || engine == null) return;
    engine.clearForcedResponses();
    _saveSelection();
  }

  /// State back to its initial values (plus the scenario's); `{{seq}}`
  /// and `sequence` counts restart.
  void resetState() {
    if (!DebugKitRuntime.isEnabled) return;
    _engine?.resetState();
  }

  /// Answers [request] from the mocks, or returns null to let it through
  /// (mocks off, not read yet, or nothing matched with `passthrough`).
  DevMockResult? handle(DevMockRequest request) {
    if (!DebugKit.isEnabled || !isActive) return null;
    return _engine!.handle(request);
  }

  void _saveSelection() {
    final config = _config;
    final engine = _engine;
    if (config == null || !config.persistSelection || engine == null) return;
    final text = jsonEncode({
      'enabled': _enabled.value,
      'scenario': engine.activeScenario?.id,
      'forced': engine.forcedResponses,
    });
    unawaited(
      _selection.write(text).catchError((Object error, StackTrace stack) {
        _report('could not keep the Mocks choices', error, stack);
      }),
    );
  }

  /// Deletes the file `DevMockConfig.persistSelection` keeps the choices
  /// in (the choices in use stay until the next restart, or the next
  /// change, which writes the file again); for
  /// `DevScope.clearPersistedData`.
  Future<void> clearPersistedSelection() async {
    if (!DebugKit.isEnabled) return;
    try {
      await _selection.delete();
    } catch (error, stackTrace) {
      _report('could not delete the kept Mocks choices', error, stackTrace);
    }
  }

  static void _report(String what, Object error, StackTrace stackTrace) {
    try {
      DebugKitRuntime.talker.warning(
        'Dev mocks: $what',
        SensitiveDataRedactor.standard.redactText('$error'),
        stackTrace,
      );
    } catch (_) {
      // The log sink failed too: mocks are debug-only, nothing more to do.
    }
  }

  /// Back to not configured, as before [configure]: the engine and the
  /// switch are dropped (a kept choices file stays). `DevScope.reset`
  /// calls it.
  @meta.internal
  void reset() {
    _generation++;
    _detachEngine();
    _config = null;
    _source = null;
    _loading = null;
    _loadState = DevMocksLoadState.idle;
    _loadError = null;
    _enabledBeforeRead = null;
    _enabled.value = false;
    notifyListenersSafely();
  }
}

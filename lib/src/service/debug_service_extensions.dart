import 'dart:convert';
import 'dart:developer' as developer;

import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/crashes/debug_crash_store.dart';
import 'package:devscope/src/kit/debug_kit.dart';
import 'package:devscope/src/network/capture/debug_network_log.dart';
import 'package:devscope/src/network/export/debug_network_har.dart';
import 'package:devscope/src/qa/debug_qa_build.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';
import 'package:devscope/src/state/debug_state_log.dart';
import 'package:devscope/src/timeline/debug_timeline.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

/// The read-only VM service extensions of the kit, for DevTools, scripts
/// and coding agents connected to a running debug build. Each answers JSON,
/// masked like everything else the kit shows:
///
/// - `ext.devscope.logs`: the last log lines (`limit`, default 300);
/// - `ext.devscope.network`: the last calls as a HAR (`limit`, default 50);
///
/// A `limit` is kept within 1 to 1000; one that is not a number gives the
/// default.
/// - `ext.devscope.timeline`: the timeline, oldest first;
/// - `ext.devscope.state`: every piece of state's status and latest value;
/// - `ext.devscope.crashes`: the recorded crashes, newest first.
///
/// Nothing can be changed through them.
///
/// Unlike the bug report, the state extension carries the (masked) values:
/// a bug report is shared with other people, while the VM service only
/// answers the debug session on the developer's own machine, which sees
/// the same values in the State tool.
const List<String> debugServiceExtensionNames = [
  _logs,
  _network,
  _timeline,
  _state,
  _crashes,
];

const String _logs = 'ext.devscope.logs';
const String _network = 'ext.devscope.network';
const String _timeline = 'ext.devscope.timeline';
const String _state = 'ext.devscope.state';
const String _crashes = 'ext.devscope.crashes';

bool _areExtensionsRegistered = false;

/// Whether [registerDebugServiceExtensions] registered them; for tests.
@visibleForTesting
bool get areDebugServiceExtensionsRegistered => _areExtensionsRegistered;

/// Registers the extensions once; a no-op when the kit is off, and in a
/// QA build.
void registerDebugServiceExtensions() {
  // Never in a QA build (a profile one keeps the VM service): the const
  // check drops the extensions from its snapshot.
  if (!DebugKit.isEnabled || DebugKit.isQaBuild) return;
  if (DebugQaBuild.isQaBuild || _areExtensionsRegistered) return;
  _areExtensionsRegistered = true;
  _register(_logs, debugLogsExtensionAnswer);
  _register(_network, debugNetworkExtensionAnswer);
  _register(
    _timeline,
    (_) => {
      'events': [
        for (final event in DebugTimeline.instance.events) event.toJson(),
      ],
    },
  );
  _register(
    _crashes,
    (_) => {
      'crashes': [
        for (final crash in DebugCrashStore.instance.crashes) crash.toJson(),
      ],
    },
  );
  _register(
    _state,
    (_) => {
      'states': [
        for (final entry in DebugStateLog.instance.entries)
          {
            'name': entry.label,
            'status': entry.status.name,
            'updates': entry.updateCount,
            'lastChangedAt': entry.lastChangedAt.toUtc().toIso8601String(),
            'value': entry.latest?.summary,
          },
      ],
    },
  );
}

/// The answer of `ext.devscope.logs`: the last `limit` log lines,
/// masked.
@visibleForTesting
Map<String, Object?> debugLogsExtensionAnswer(Map<String, String> parameters) {
  final limit = debugServiceExtensionLimit(parameters, defaultLimit: 300);
  final lines = [
    for (final logData in DebugKitRuntime.talker.history)
      logData.generateTextMessage(),
  ];
  final kept = lines.length > limit
      ? lines.sublist(lines.length - limit)
      : lines;
  return {
    'lines': [
      for (final line in kept)
        SensitiveDataRedactor.standard.truncateAndMask(line),
    ],
  };
}

/// The answer of `ext.devscope.network`: the last `limit` calls as a
/// HAR.
@visibleForTesting
Map<String, Object?> debugNetworkExtensionAnswer(
  Map<String, String> parameters,
) {
  final limit = debugServiceExtensionLimit(parameters, defaultLimit: 50);
  return debugHarMapFor(DebugNetworkLog.instance.calls.take(limit).toList());
}

/// The `limit` parameter, kept within 1 to 1000; [defaultLimit] when it is
/// missing or not a number.
@visibleForTesting
int debugServiceExtensionLimit(
  Map<String, String> parameters, {
  required int defaultLimit,
}) {
  final limit = int.tryParse(parameters['limit'] ?? '') ?? defaultLimit;
  return limit.clamp(1, 1000);
}

void _register(
  String name,
  Map<String, Object?> Function(Map<String, String> parameters) answer,
) {
  developer.registerExtension(name, (method, parameters) async {
    try {
      return developer.ServiceExtensionResponse.result(
        jsonEncode(answer(parameters)),
      );
    } catch (error, stackTrace) {
      DebugKitRuntime.talker.error(
        'Debug kit: $name could not answer',
        error,
        stackTrace,
      );
      // The stack stays in the app's log: the answer names the error only.
      return developer.ServiceExtensionResponse.error(
        developer.ServiceExtensionResponse.extensionError,
        SensitiveDataRedactor.standard.redactText('$error'),
      );
    }
  });
}

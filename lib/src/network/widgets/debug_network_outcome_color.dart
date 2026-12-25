import 'package:devscope/src/network/models/debug_network_call.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// The color the inspector gives each call outcome.
extension DebugNetworkOutcomeColor on DebugNetworkCallOutcome {
  Color get color => switch (this) {
    DebugNetworkCallOutcome.pending => DkColors.gray500,
    DebugNetworkCallOutcome.success => DkColors.success,
    DebugNetworkCallOutcome.clientError => DkColors.warning,
    DebugNetworkCallOutcome.serverError => DkColors.error,
    DebugNetworkCallOutcome.failed => DkColors.error,
  };
}

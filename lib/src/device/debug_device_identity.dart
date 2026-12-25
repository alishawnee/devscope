import 'package:device_info_plus/device_info_plus.dart';
import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:flutter/foundation.dart';

/// Which device this is.
@immutable
class DebugDeviceIdentity {
  const DebugDeviceIdentity({
    this.model,
    this.vendorId,
    this.isPhysical = true,
  });

  /// Of the device info [info] the platform gave. The web, Windows and Linux
  /// have no model here.
  factory DebugDeviceIdentity.of(BaseDeviceInfo info) => switch (info) {
    AndroidDeviceInfo(
      :final manufacturer,
      :final model,
      :final isPhysicalDevice,
    ) =>
      DebugDeviceIdentity(
        model: debugAndroidModelLabel(manufacturer, model),
        isPhysical: isPhysicalDevice,
      ),
    IosDeviceInfo(
      :final modelName,
      :final identifierForVendor,
      :final isPhysicalDevice,
      :final utsname,
    ) =>
      DebugDeviceIdentity(
        // A device newer than the plugin: Apple's code for it still tells
        // which one it is.
        model: modelName == _unknownModel ? utsname.machine : modelName,
        vendorId: identifierForVendor,
        isPhysical: isPhysicalDevice,
      ),
    MacOsDeviceInfo(:final model) => DebugDeviceIdentity(model: model),
    _ => const DebugDeviceIdentity(),
  };

  static const String _unknownModel = 'Unknown device';

  /// `iPhone 15 Pro` (or `iPhone19,5` when it is newer than the plugin),
  /// `samsung SM-S911B`.
  final String? model;

  /// iOS's id of the device for the apps of one company (it changes once
  /// all of them are deleted). Null on Android, which gives none.
  final String? vendorId;

  /// False on a simulator or an emulator.
  final bool isPhysical;

  /// The model alone, for a bug report: no device identifier.
  Map<String, String> get modelRows => {
    if (model case final model? when model.isNotEmpty)
      'Model': isPhysical ? model : '$model (simulator)',
  };

  /// The model, and the id when there is one.
  Map<String, String> get rows => {
    ...modelRows,
    if (vendorId case final vendorId? when vendorId.isNotEmpty)
      'Device ID': vendorId,
  };
}

/// `samsung SM-S911B`; the maker is not said twice (`OnePlus 12`).
String debugAndroidModelLabel(String manufacturer, String model) =>
    model.toLowerCase().startsWith(manufacturer.toLowerCase())
    ? model
    : '$manufacturer $model';

/// Reads the [DebugDeviceIdentity] from the platform; an empty one when it
/// cannot give it, or not within [timeout].
class DebugDeviceIdentityReader {
  DebugDeviceIdentityReader({
    Future<DebugDeviceIdentity> Function()? read,
    this.timeout = defaultTimeout,
  }) : _read = read ?? _readFromPlatform;

  static const Duration defaultTimeout = Duration(seconds: 2);

  final Future<DebugDeviceIdentity> Function() _read;
  final Duration timeout;

  static Future<DebugDeviceIdentity> _readFromPlatform() async =>
      DebugDeviceIdentity.of(await DeviceInfoPlugin().deviceInfo);

  Future<DebugDeviceIdentity> read() async {
    try {
      return await _read().timeout(timeout);
    } catch (error, stackTrace) {
      // No plugin in a test, or a platform it does not know.
      DebugKitRuntime.talker.debug(
        'Device: the device model could not be read',
        error,
        stackTrace,
      );
      return const DebugDeviceIdentity();
    }
  }
}

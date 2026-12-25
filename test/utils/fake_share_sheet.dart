import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Stands in for the platform share sheet and the temporary directory the
/// share_plus method channel writes in-memory files to.
class FakeShareSheet {
  FakeShareSheet._(this.temporaryDirectory);

  factory FakeShareSheet.install() {
    final sheet = FakeShareSheet._(
      Directory.systemTemp.createTempSync('debug_share_test'),
    );
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_pathProviderChannel, (call) async {
      return sheet.temporaryDirectory.path;
    });
    messenger.setMockMethodCallHandler(_shareChannel, (call) async {
      if (sheet.error case final error?) throw error;
      sheet.sharedArguments.add(
        Map<String, Object?>.from(call.arguments as Map<Object?, Object?>),
      );
      return 'shared';
    });
    return sheet;
  }

  static const MethodChannel _shareChannel = MethodChannel(
    'dev.fluttercommunity.plus/share',
  );
  static const MethodChannel _pathProviderChannel = MethodChannel(
    'plugins.flutter.io/path_provider',
  );

  final Directory temporaryDirectory;
  final List<Map<String, Object?>> sharedArguments = [];
  PlatformException? error;

  void uninstall() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_shareChannel, null);
    messenger.setMockMethodCallHandler(_pathProviderChannel, null);
    temporaryDirectory.deleteSync(recursive: true);
  }
}

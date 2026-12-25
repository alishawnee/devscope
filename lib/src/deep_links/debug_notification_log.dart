import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/deep_links/debug_deep_link.dart';
import 'package:devscope/src/deep_links/debug_test_notification.dart';
import 'package:devscope/src/kit/debug_kit.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';
import 'package:devscope/src/shared/debug_build_safe_notifier.dart';
import 'package:devscope/src/shared/debug_ring_buffer.dart';
import 'package:devscope/src/timeline/debug_timeline.dart';
import 'package:devscope/src/timeline/debug_timeline_event.dart';
import 'package:flutter/foundation.dart';

/// A push notification the app received, its texts and data masked.
class DebugNotification {
  DebugNotification({
    required this.at,
    required this.data,
    this.id,
    this.title,
    this.body,
    this.link,
    this.wasTapped = false,
    this.isTest = false,
  });

  final DateTime at;

  /// The push library's id of the message.
  final String? id;
  final String? title;
  final String? body;

  /// The payload.
  final Object? data;

  /// Where it leads, as received, for opening it. Not masked: never show
  /// it as it is.
  final Uri? link;

  /// Whether the user opened the app with it.
  bool wasTapped;

  /// Whether it was sent from the panel, not by a push server.
  final bool isTest;

  /// Why the app could not handle a test one, masked.
  String? error;
}

/// The push notifications the app received, for the Deep links tool: the
/// last [capacity], in memory only.
///
/// The kit depends on no push library; hand it each message:
///
/// ```dart
/// FirebaseMessaging.onMessage.listen(
///   (message) => DebugNotificationLog.instance.record(
///     id: message.messageId,
///     title: message.notification?.title,
///     body: message.notification?.body,
///     data: message.data,
///   ),
/// );
/// ```
class DebugNotificationLog extends ChangeNotifier with DebugBuildSafeNotifier {
  DebugNotificationLog({this._clock = DateTime.now});

  static const int capacity = 50;

  static final DebugNotificationLog instance = DebugNotificationLog();

  final DateTime Function() _clock;
  final DebugRingBuffer<DebugNotification> _notifications = DebugRingBuffer(
    capacity,
  );

  List<DebugNotification> get newestFirst => _notifications.newestFirst;

  int get length => _notifications.length;

  int _testCount = 0;

  /// The last one [sendTest] handed over, as it was written, to send it
  /// again; null after [clear].
  DebugTestNotification? get lastTest => _lastTest;
  DebugTestNotification? _lastTest;

  /// Keeps a notification, masked. [link] is where it leads; when null, it
  /// is looked for in [data] (`link`, `deep_link`, `action_url`, `route`…).
  ///
  /// Set [isTapped] for a message the user opened the app with. A message
  /// with the [id] of one already listed is not listed twice: that one is
  /// marked as tapped.
  ///
  /// A no-op when the kit is off (always in release builds) or the tool is
  /// hidden.
  void record({
    String? id,
    String? title,
    String? body,
    Map<String, Object?> data = const {},
    Uri? link,
    bool isTapped = false,
  }) {
    if (!_isRecording) return;
    final listed = id == null
        ? null
        : _notifications.items.where((item) => item.id == id).firstOrNull;
    if (listed != null) {
      if (!isTapped || listed.wasTapped) return;
      listed.wasTapped = true;
      notifyListenersSafely();
      _recordStep(isTapped: true);
      return;
    }
    _add(
      id: id,
      title: title,
      body: body,
      data: data,
      link: link,
      isTapped: isTapped,
    );
  }

  /// Lists [notification] as a test one and hands it to the app
  /// (`DevScopeConfig.onTestNotification`), with an id of its own: the
  /// app's handler may [record] it too, it stays one entry. A failing
  /// handler is logged and kept on the entry, never thrown.
  ///
  /// A no-op without that handler, and whenever [record] is one.
  Future<void> sendTest(DebugTestNotification notification) async {
    final onTestNotification = DebugKitRuntime.config.onTestNotification;
    if (!_isRecording || onTestNotification == null) return;
    final sent = DebugTestNotification(
      id: 'test-${_clock().microsecondsSinceEpoch}-${++_testCount}',
      title: notification.title,
      body: notification.body,
      data: notification.data,
      isTapped: notification.isTapped,
    );
    _lastTest = sent;
    final listed = _add(
      id: sent.id,
      title: sent.title,
      body: sent.body,
      data: sent.data,
      isTapped: sent.isTapped,
      isTest: true,
    );
    try {
      await onTestNotification(sent);
    } catch (error, stackTrace) {
      final maskedError = SensitiveDataRedactor.standard.truncateAndMask(
        '$error',
      );
      DebugKitRuntime.talker.error(
        'Debug deep links: the app could not handle a test notification',
        maskedError,
        stackTrace,
      );
      listed.error = maskedError;
      notifyListenersSafely();
    }
  }

  static bool get _isRecording =>
      DebugKit.isEnabled &&
      DebugKitRuntime.isEnabled &&
      !DebugKitRuntime.isHidden(DebugBuiltInModuleIds.deepLinks);

  DebugNotification _add({
    required String? id,
    required String? title,
    required String? body,
    required Map<String, Object?> data,
    required bool isTapped,
    Uri? link,
    bool isTest = false,
  }) {
    const redactor = SensitiveDataRedactor.standard;
    final notification = DebugNotification(
      id: id,
      at: _clock(),
      title: title == null ? null : redactor.truncateAndMask(title),
      body: body == null ? null : redactor.truncateAndMask(body),
      data: redactor.redactValue(maskDebugLinksIn(data)),
      link: link ?? debugDeepLinkIn(data),
      wasTapped: isTapped,
      isTest: isTest,
    );
    _notifications.add(notification);
    notifyListenersSafely();
    _recordStep(isTapped: isTapped, isTest: isTest);
    return notification;
  }

  /// Without the notification's text, which may name a person: the timeline
  /// goes into bug reports.
  static void _recordStep({required bool isTapped, bool isTest = false}) =>
      DebugTimeline.instance.record(DebugTimelineEventKind.lifecycle, switch ((
        isTest,
        isTapped,
      )) {
        (true, true) => 'Test notification tapped',
        (true, false) => 'Test notification received',
        (false, true) => 'Notification tapped',
        (false, false) => 'Notification received',
      });

  void clear() {
    _notifications.clear();
    _lastTest = null;
    notifyListenersSafely();
  }
}

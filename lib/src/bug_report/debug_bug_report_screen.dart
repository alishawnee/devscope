import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:devscope/src/bug_report/annotation/debug_annotation_mark.dart';
import 'package:devscope/src/bug_report/annotation/debug_annotation_painter.dart';
import 'package:devscope/src/bug_report/debug_bug_report.dart';
import 'package:devscope/src/bug_report/debug_bug_report_builder.dart';
import 'package:devscope/src/bug_report/debug_bug_report_sharer.dart';
import 'package:devscope/src/bug_report/recording/debug_recorded_picture.dart';
import 'package:devscope/src/bug_report/recording/debug_recording_card.dart';
import 'package:devscope/src/bug_report/recording/debug_screen_recorder.dart';
import 'package:devscope/src/bug_report/widgets/debug_screenshot_annotation_card.dart';
import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/device/debug_device_identity.dart';
import 'package:devscope/src/device/debug_device_rows.dart';
import 'package:devscope/src/device/debug_power_and_network.dart';
import 'package:devscope/src/kit/debug_panel_snapshot.dart';
import 'package:devscope/src/kit/debug_panel_state.dart';
import 'package:devscope/src/panel/debug_panel_opener.dart';
import 'package:devscope/src/platform/debug_platform.dart';
import 'package:devscope/src/shared/debug_share_origin.dart';
import 'package:devscope/src/ui/debug_dark_mode_lock.dart';
import 'package:devscope/src/ui/debug_dark_mode_while_open.dart';
import 'package:devscope/src/ui/debug_kit_route.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_key_value_block.dart';
import 'package:devscope/src/ui/widgets/debug_section_card.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:talker_flutter/talker_flutter.dart';

/// Opens the panel on [navigator] at the bug report, as a tap on the bug
/// button and on its tile do; for a recording that ends.
Future<void> openDebugBugReport(NavigatorState navigator) async {
  await DebugPanelOpener.open(navigator);
  if (!navigator.mounted || !DebugPanelState.isOpen.value) return;
  unawaited(
    navigator.push(
      debugKitRoute<void>(
        name: DebugPanelState.moduleRouteName('bug-report'),
        builder: (context) => const DebugBugReportScreen(),
      ),
    ),
  );
}

/// A one-tap bug report: the screen the panel was opened from (marked up
/// and with personal data hidden), a description, the device and app, the
/// route, the last log lines and the last calls, all masked, shared through
/// the share sheet.
class DebugBugReportScreen extends StatefulWidget {
  const DebugBugReportScreen({
    super.key,
    this.snapshot,
    this.builder,
    this.share,
    this.powerAndNetworkReader,
    this.identityReader,
    this.recorder,
  });

  /// [DebugScreenRecorder.instance] when null.
  final DebugScreenRecorder? recorder;

  /// Builds the report from the kit's logs and settings; a
  /// [DebugBugReportBuilder] over the kit's own when null. The screen logs
  /// to its `talker` and counts the calls of its `networkLog`.
  final DebugBugReportBuilder? builder;

  /// Reads the network and battery for the report; the platform's when
  /// null.
  final DebugPowerAndNetworkReader? powerAndNetworkReader;

  /// Reads the device's model for the report; the platform's when null.
  final DebugDeviceIdentityReader? identityReader;

  /// [DebugPanelSnapshot.latest] when null. Its screenshot is left out when
  /// `DevScopeConfig.capturesScreenshots` is off.
  final DebugPanelSnapshot? snapshot;

  /// Shares the report; the share sheet ([shareDebugBugReport], anchored to
  /// the Share report button) when null.
  final Future<void> Function(DebugBugReport report)? share;

  @override
  State<DebugBugReportScreen> createState() => _DebugBugReportScreenState();
}

class _DebugBugReportScreenState extends State<DebugBugReportScreen>
    with DebugDarkModeWhileOpen {
  /// What was written before the panel closed to record the steps.
  static String draftDescription = '';

  final TextEditingController descriptionController = TextEditingController(
    text: draftDescription,
  );
  late final DebugScreenRecorder recorder =
      widget.recorder ?? DebugScreenRecorder.instance;
  late final DebugPanelSnapshot? snapshot =
      widget.snapshot ?? DebugPanelSnapshot.latest;
  late final Future<PackageInfo?> packageInfoRead = readPackageInfo();
  List<DebugAnnotationMark> marks = const [];
  DebugAnnotationTool tool = DebugAnnotationTool.draw;
  bool isSharing = false;

  /// The recording that left in a shared report.
  DebugScreenRecording? sharedRecording;
  final GlobalKey shareButtonKey = GlobalKey();

  late final DebugBugReportBuilder reportBuilder =
      widget.builder ?? DebugBugReportBuilder();

  Talker get talker => reportBuilder.talker;

  /// False when the app turned screenshots off: no screenshot is shown or
  /// attached, even one given with [DebugBugReportScreen.snapshot].
  bool get capturesScreenshots => DebugKitRuntime.config.capturesScreenshots;

  ui.Image? get screenshot => capturesScreenshots ? snapshot?.screenshot : null;

  DebugScreenRecording? get recording =>
      capturesScreenshots ? recorder.recording : null;

  @override
  void initState() {
    super.initState();
    unawaited(packageInfoRead);
    draftDescription = '';
    recorder.addListener(rebuild);
  }

  @override
  void dispose() {
    recorder.removeListener(rebuild);
    // Not in the next bug's report too. Until now, it could be shared again.
    final sharedRecording = this.sharedRecording;
    if (sharedRecording != null &&
        identical(recorder.recording, sharedRecording)) {
      recorder.clear();
    }
    descriptionController.dispose();
    super.dispose();
  }

  void rebuild() => setState(() {});

  void recordSteps() {
    draftDescription = descriptionController.text;
    recorder.start();
    if (DebugPanelState.isOpen.value) {
      DebugPanelState.closeOn(Navigator.of(context));
    }
  }

  Future<PackageInfo?> readPackageInfo() async {
    try {
      return await PackageInfo.fromPlatform();
    } catch (error, stackTrace) {
      talker.warning('Bug report: no package info', error, stackTrace);
      return null;
    }
  }

  void addMark(DebugAnnotationMark mark) =>
      setState(() => marks = [...marks, mark]);

  void undoMark() {
    if (marks.isEmpty) return;
    setState(() => marks = marks.sublist(0, marks.length - 1));
  }

  void clearMarks() => setState(() => marks = const []);

  /// The screenshot with the tester's marks, or null when it cannot be
  /// encoded: the report then goes without it, never with the unmarked
  /// screen (the marks may hide personal data).
  Future<Uint8List?> _markedScreenshotPng(ui.Image screenshot) async {
    try {
      return await composeDebugAnnotatedScreenshot(screenshot, marks);
    } catch (error, stackTrace) {
      talker.warning(
        'Bug report: the screenshot could not be encoded; sent without it',
        error,
        stackTrace,
      );
      return null;
    }
  }

  /// The report, or null when the screen was closed while it was built:
  /// the tester left, which is not a failure.
  Future<DebugBugReport?> buildReport() async {
    final screenshot = this.screenshot;
    final screenshotPng = screenshot == null
        ? null
        : await _markedScreenshotPng(screenshot);
    final (packageInfo, powerAndNetworkRows, identity) = await (
      packageInfoRead.timeout(
        DebugDeviceIdentityReader.defaultTimeout,
        onTimeout: () {
          talker.warning('Bug report: the platform gave no package info');
          return null;
        },
      ),
      (widget.powerAndNetworkReader ?? DebugPowerAndNetworkReader()).readRows(),
      (widget.identityReader ?? DebugDeviceIdentityReader()).read(),
    ).wait;
    if (!mounted) return null;
    return reportBuilder.build(
      description: descriptionController.text,
      routeLocation: snapshot?.routeLocation ?? 'unknown',
      deviceRows: {
        ...identity.modelRows,
        ...debugDeviceRows(
          mediaQuery: MediaQuery.of(context),
          operatingSystem: DebugPlatform.operatingSystem,
          operatingSystemVersion: DebugPlatform.operatingSystemVersion,
          appLocale: Localizations.localeOf(context),
          appBrightness: debugAppBrightness(context),
        ),
        ...powerAndNetworkRows,
      },
      packageInfo: packageInfo,
      screenshotPng: screenshotPng,
      recordingGif: recording?.gif,
    );
  }

  Future<void> shareReport() async {
    // Read before the button turns into its loading state.
    final origin = debugShareOriginOf(shareButtonKey.currentContext);
    final recording = this.recording;
    setState(() => isSharing = true);
    try {
      final report = await buildReport();
      if (report == null) return;
      final share = widget.share;
      if (share != null) {
        await share(report);
      } else {
        await shareDebugBugReport(report, sharePositionOrigin: origin);
      }
      sharedRecording = recording;
    } catch (error, stackTrace) {
      talker.error('Bug report could not be shared', error, stackTrace);
      if (mounted) {
        DkToast.showError(context, 'The report could not be shared');
      }
    } finally {
      if (mounted) setState(() => isSharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenshot = this.screenshot;
    final networkCallCount = reportBuilder.networkLog.calls.length;
    final attachments = {
      'bug-report.txt': 'description, route, device, app and debug state',
      if (screenshot != null) 'screenshot.png': 'with your marks',
      if (recording case final recording?)
        'recording.gif': '${recording.summary}, not masked',
      if (reportBuilder.hasTimeline)
        'timeline.txt': 'what you did in the app before this, masked',
      if (reportBuilder.hasState)
        'state.txt': 'names and statuses of the app state, no values',
      if (reportBuilder.hasCrashes)
        'crashes.txt':
            'last ${DebugBugReportBuilder.maxCrashes} crashes at most, masked',
      'logs.txt': 'last ${DebugBugReport.maxLogLines} log lines, masked',
      'network.har':
          'last ${networkCallCount.clamp(0, DebugBugReport.maxNetworkCalls)} '
          'calls, masked',
    };

    return DkPanelPage(
      title: const DkText('Report a bug', style: DkTextStyle.titleLg),
      body: ListView(
        padding: DkSpacing.space4.allInsets,
        children: [
          if (screenshot != null)
            DebugScreenshotAnnotationCard(
              screenshot: screenshot,
              marks: marks,
              tool: tool,
              onToolSelected: (selectedTool) =>
                  setState(() => tool = selectedTool),
              onMarkAdded: addMark,
              onUndo: undoMark,
              onClear: clearMarks,
            )
          else if (capturesScreenshots)
            const DkText(
              'No screenshot. Open the debug panel from the bug button on '
              'the screen to report, and it is captured.',
              style: DkTextStyle.caption,
            ),
          if (capturesScreenshots) ...[
            DkSpacing.verticalSpaceMd,
            DebugRecordingCard(
              recorder: recorder,
              canRecord: canRecordDebugApp,
              onRecord: recordSteps,
            ),
          ],
          DkSpacing.verticalSpaceMd,
          DkTextField(
            controller: descriptionController,
            label: 'What happened?',
            isProse: true,
            placeholder: 'Steps, what you expected and what you saw',
            maxLines: 6,
            minLines: 3,
          ),
          DkSpacing.verticalSpaceMd,
          DebugSectionCard(
            title: 'Attached',
            icon: Icons.attach_file,
            iconColor: DkColors.info,
            child: DebugKeyValueBlock(entries: attachments),
          ),
          DkSpacing.verticalSpaceLg,
          DkButton.primary(
            key: shareButtonKey,
            text: 'Share report',
            isFullWidth: true,
            isLoading: isSharing,
            onPressed: isSharing ? null : shareReport,
          ),
        ],
      ),
    );
  }
}

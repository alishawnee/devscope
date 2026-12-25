// Writes the pub.dev screenshots to doc/screenshots/: the real panel
// screens, drawn with the real Roboto and Material Icons fonts, filled with
// made-up data. Skipped by `flutter test` (see dart_test.yaml); run it with
// tool/make_screenshots.sh.
@Tags(['screenshots'])
library;

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:devscope/devscope.dart';
import 'package:devscope/src/bug_report/debug_bug_report_screen.dart';
import 'package:devscope/src/bug_report/widgets/debug_screenshot_editor.dart';
import 'package:devscope/src/crashes/debug_crash.dart';
import 'package:devscope/src/crashes/debug_crash_store.dart';
import 'package:devscope/src/kit/debug_panel_snapshot.dart';
import 'package:devscope/src/mock/app/debug_mocks_screen.dart';
import 'package:devscope/src/network/capture/debug_network_log.dart';
import 'package:devscope/src/network/screens/debug_network_call_screen.dart';
import 'package:devscope/src/network/screens/debug_network_chaos_screen.dart';
import 'package:devscope/src/network/screens/debug_network_inspector_screen.dart';
import 'package:devscope/src/timeline/debug_timeline.dart';
import 'package:devscope/src/timeline/debug_timeline_event.dart';
import 'package:devscope/src/ui_overrides/debug_ui_overrides_screen.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;

/// A 390 x 844 point phone (iPhone 12 to 15) at 2x: 780 x 1688 pixels,
/// sharp on pub.dev and a few hundred KB per image.
const Size _phoneSize = Size(390, 844);
const double _pixelRatio = 2;
const double _statusBarHeight = 47;
const double _homeIndicatorHeight = 34;

/// Where the images go, from the package root (`flutter test` runs there).
const String _outputDirectory = 'doc/screenshots';

final GlobalKey _boundaryKey = GlobalKey();

/// The id of the call the call screen shows; set by [_seedNetwork].
late int _transferCallId;

void main() {
  setUpAll(_loadRealFonts);

  setUp(_seedKit);

  tearDown(DevScope.reset);

  testWidgets('home', (tester) async {
    await _capture(tester, 'home', const DebugHomeScreen());
  });

  testWidgets('network inspector', (tester) async {
    await _capture(
      tester,
      'network_inspector',
      const DebugNetworkInspectorScreen(),
    );
  });

  testWidgets('network call', (tester) async {
    await _capture(
      tester,
      'network_call',
      DebugNetworkCallScreen(callId: _transferCallId),
    );
  });

  testWidgets('network chaos', (tester) async {
    await _capture(tester, 'network_chaos', const DebugNetworkChaosScreen());
  });

  testWidgets('mocks', (tester) async {
    await _capture(tester, 'mocks', const DebugMocksScreen());
  });

  testWidgets('bug report', (tester) async {
    final appScreenshot = await _captureFakeAppScreen(tester);
    DebugPanelSnapshot.keepLatest(
      DebugPanelSnapshot(
        capturedAt: DateTime(2026, 12, 22, 9, 41),
        routeLocation: '/wallet',
        screenshot: appScreenshot,
      ),
    );
    await _capture(
      tester,
      'bug_report',
      const DebugBugReportScreen(),
      prepare: _annotateBugReport,
    );
  });

  testWidgets('UI and accessibility', (tester) async {
    DebugUiOverrides.instance
      ..setTextScale(1.3)
      ..setColorVision(DebugColorVision.deuteranopia)
      ..setTapTargetAuditShown(true)
      ..setTouchesShown(true);
    await _capture(tester, 'ui_accessibility', const DebugUiOverridesScreen());
  });
}

// ---------------------------------------------------------------------------
// Fonts

/// Loads Roboto and Material Icons from the Flutter SDK, so the images show
/// real text and icons instead of the test font's boxes.
Future<void> _loadRealFonts() async {
  final fontsDirectory = _materialFontsDirectory();
  final roboto = FontLoader('Roboto');
  final robotoFiles = fontsDirectory.listSync().whereType<File>().where((file) {
    final name = p.basename(file.path);
    return name.startsWith('Roboto-') && name.endsWith('.ttf');
  }).toList()..sort((first, second) => first.path.compareTo(second.path));
  if (robotoFiles.isEmpty) {
    throw StateError('No Roboto-*.ttf in ${fontsDirectory.path}');
  }
  for (final file in robotoFiles) {
    roboto.addFont(_fontBytes(file));
  }
  await roboto.load();

  final iconsFile = File(
    p.join(fontsDirectory.path, 'MaterialIcons-Regular.otf'),
  );
  if (!iconsFile.existsSync()) {
    throw StateError('No MaterialIcons-Regular.otf in ${fontsDirectory.path}');
  }
  await (FontLoader('MaterialIcons')..addFont(_fontBytes(iconsFile))).load();

  // Code blocks ask for `monospace`: the first monospaced font found on
  // this computer, else Roboto (the text still reads, unaligned).
  final monospaceFile = _monospaceFontFiles
      .map(File.new)
      .firstWhere(
        (file) => file.existsSync(),
        orElse: () => robotoFiles.firstWhere(
          (file) => p.basename(file.path) == 'Roboto-Regular.ttf',
          orElse: () => robotoFiles.first,
        ),
      );
  await (FontLoader('monospace')..addFont(_fontBytes(monospaceFile))).load();
}

const List<String> _monospaceFontFiles = [
  // macOS
  '/System/Library/Fonts/SFNSMono.ttf',
  '/System/Library/Fonts/Supplemental/Courier New.ttf',
  // Linux
  '/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf',
  '/usr/share/fonts/TTF/DejaVuSansMono.ttf',
  // Windows
  r'C:\Windows\Fonts\consola.ttf',
];

Future<ByteData> _fontBytes(File file) async =>
    ByteData.sublistView(file.readAsBytesSync());

/// `<flutter>/bin/cache/artifacts/material_fonts`, found from FLUTTER_ROOT
/// (set by the `flutter` command) or from the test runner, which runs from
/// `<flutter>/bin/cache/artifacts/engine/<platform>/flutter_tester`.
Directory _materialFontsDirectory() {
  final flutterRoot = Platform.environment['FLUTTER_ROOT'];
  final candidates = [
    if (flutterRoot != null && flutterRoot.isNotEmpty)
      p.join(flutterRoot, 'bin', 'cache', 'artifacts', 'material_fonts'),
    p.normalize(
      p.join(
        p.dirname(Platform.resolvedExecutable),
        '..',
        '..',
        'material_fonts',
      ),
    ),
  ];
  for (final candidate in candidates) {
    final directory = Directory(candidate);
    if (directory.existsSync()) return directory;
  }
  throw StateError(
    'The Flutter material fonts were not found (looked in '
    '${candidates.join(', ')}). Run `flutter precache` and try again.',
  );
}

// ---------------------------------------------------------------------------
// Capture

/// Draws [screen] on the phone, lets [prepare] act on it, and writes it to
/// doc/screenshots/[name].png.
Future<void> _capture(
  WidgetTester tester,
  String name,
  Widget screen, {
  Future<void> Function(WidgetTester tester)? prepare,
}) async {
  _usePhone(tester);
  // The test binding turns shadows off; the cards and sheets need them.
  debugDisableShadows = false;
  try {
    await tester.pumpWidget(_Phone(child: screen));
    await _settle(tester);
    if (prepare != null) {
      await prepare(tester);
      await _settle(tester);
    }
    final png = await _pngOfBoundary(tester);
    final file = File(p.join(_outputDirectory, '$name.png'));
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(png);
    // ignore: avoid_print
    print('Wrote ${file.path} (${(png.length / 1024).round()} KB)');
  } finally {
    debugDisableShadows = true;
  }
}

void _usePhone(WidgetTester tester) {
  tester.view
    ..physicalSize = _phoneSize * _pixelRatio
    ..devicePixelRatio = _pixelRatio
    ..padding = const FakeViewPadding(
      top: _statusBarHeight * _pixelRatio,
      bottom: _homeIndicatorHeight * _pixelRatio,
    )
    ..viewPadding = const FakeViewPadding(
      top: _statusBarHeight * _pixelRatio,
      bottom: _homeIndicatorHeight * _pixelRatio,
    );
  addTearDown(tester.view.reset);
}

/// Pumps frames until nothing is scheduled, or for 3 seconds of animation
/// at most: a spinner never settles, and must not fail the capture.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  var frames = 0;
  while (tester.binding.hasScheduledFrame && frames++ < 30) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<Uint8List> _pngOfBoundary(WidgetTester tester) async {
  final image = await _imageOfBoundary(tester);
  final png = await tester.runAsync(() async {
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    return bytes!.buffer.asUint8List();
  });
  image.dispose();
  return png!;
}

Future<ui.Image> _imageOfBoundary(WidgetTester tester) async {
  final boundary =
      _boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await tester.runAsync(
    () => boundary.toImage(pixelRatio: _pixelRatio),
  );
  return image!;
}

/// The phone: the app under a status bar, captured by [_boundaryKey].
class _Phone extends StatelessWidget {
  const _Phone({required this.child, this.theme});

  final Widget child;
  final ThemeData? theme;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      key: _boundaryKey,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme,
        home: child,
        builder: (context, app) => Stack(
          children: [
            app!,
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: _statusBarHeight,
              child: _StatusBar(
                color: theme?.brightness == Brightness.light
                    ? Colors.black
                    : Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusBar extends StatelessWidget {
  const _StatusBar({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    final textStyle = TextStyle(
      color: color,
      fontSize: 16,
      fontWeight: FontWeight.w600,
    );
    return IgnorePointer(
      // Without a Material above it, Flutter underlines the clock in yellow.
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(32, 14, 24, 0),
          child: Row(
            children: [
              Text('9:41', style: textStyle),
              const Spacer(),
              Icon(Icons.signal_cellular_alt, size: 18, color: color),
              const SizedBox(width: 6),
              Icon(Icons.wifi, size: 18, color: color),
              const SizedBox(width: 6),
              Icon(Icons.battery_full, size: 18, color: color),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Bug report

/// The app screen the tester reports on: drawn, then kept as an image.
Future<ui.Image> _captureFakeAppScreen(WidgetTester tester) async {
  _usePhone(tester);
  await tester.pumpWidget(
    _Phone(
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF2563EB),
      ),
      child: const _FakeWalletScreen(),
    ),
  );
  await _settle(tester);
  return _imageOfBoundary(tester);
}

/// Hides the card number with a box, circles the failed offers banner,
/// types a description, and scrolls the marks and the text into view.
///
/// Each stroke starts sideways: the page's vertical scroll would take a
/// stroke that starts downwards.
Future<void> _annotateBugReport(WidgetTester tester) async {
  final editor = find.byType(DebugScreenshotEditor);
  final rect = tester.getRect(editor);
  Offset at(double x, double y) =>
      rect.topLeft + Offset(rect.width * x, rect.height * y);

  await tester.tap(find.text('Hide'));
  await tester.pump();
  final box = await tester.startGesture(at(0.09, 0.255));
  await box.moveTo(at(0.30, 0.26));
  await box.moveTo(at(0.73, 0.30));
  await box.up();
  await tester.pump();

  await tester.tap(find.text('Draw'));
  await tester.pump();
  final center = at(0.5, 0.487);
  final radius = Size(rect.width * 0.48, rect.height * 0.05);
  Offset onCircle(double angle) =>
      center +
      Offset(radius.width * math.cos(angle), radius.height * math.sin(angle));
  // From the top of the circle, going right, a little past a full turn.
  final circle = await tester.startGesture(onCircle(-math.pi / 2));
  for (var step = 1; step <= 40; step++) {
    await circle.moveTo(onCircle(-math.pi / 2 + step / 36 * 2 * math.pi));
  }
  await circle.up();
  await tester.pump();

  final list = find.byType(ListView).first;
  final scrollable = tester.state<ScrollableState>(
    find.descendant(of: list, matching: find.byType(Scrollable)).first,
  );
  // The list builds only what is near the screen: the description is below
  // the screenshot and the recording. Twice, as the first jump goes to an
  // estimated end.
  for (var jump = 0; jump < 2; jump++) {
    scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
    await tester.pump();
  }
  await tester.enterText(
    find.byType(TextField),
    'Offers fail to load after a transfer. Pull to refresh does not help.',
  );
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();

  scrollable.position.jumpTo(0);
  await tester.pump();
  final editorTop = tester.getRect(editor).top - tester.getRect(list).top;
  scrollable.position.jumpTo(math.max(0, editorTop + rect.height * 0.24 - 8));
}

class _FakeWalletScreen extends StatelessWidget {
  const _FakeWalletScreen();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Wallet')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: colors.primary,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Balance',
                    style: TextStyle(color: colors.onPrimary.withAlpha(200)),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'IQD 1,250,000',
                    style: TextStyle(
                      color: colors.onPrimary,
                      fontSize: 30,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    '4532 8810 2291 9012',
                    style: TextStyle(
                      color: colors.onPrimary,
                      fontSize: 18,
                      letterSpacing: 2,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              for (final (icon, label) in const [
                (Icons.send, 'Send'),
                (Icons.qr_code_scanner, 'Pay'),
                (Icons.add_card, 'Top up'),
                (Icons.receipt_long, 'Bills'),
              ])
                Expanded(
                  child: Column(
                    children: [
                      CircleAvatar(
                        backgroundColor: colors.primaryContainer,
                        child: Icon(icon, color: colors.primary),
                      ),
                      const SizedBox(height: 6),
                      Text(label),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colors.errorContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(Icons.error_outline, color: colors.error),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text("Couldn't load your offers. Try again later."),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text('Recent', style: Theme.of(context).textTheme.titleMedium),
          for (final (title, amount) in const [
            ('Transfer to Sara', '- 25,000'),
            ('Electricity bill', '- 42,500'),
            ('Salary', '+ 950,000'),
            ('Coffee shop', '- 6,000'),
            ('Mobile top up', '- 10,000'),
          ])
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const CircleAvatar(child: Icon(Icons.swap_horiz)),
              title: Text(title),
              subtitle: const Text('Today'),
              trailing: Text(amount),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Made-up data

final DateTime _now = DateTime(2026, 12, 22, 9, 41);

Future<void> _seedKit() async {
  PackageInfo.setMockInitialValues(
    appName: 'Demo Wallet',
    packageName: 'com.example.wallet',
    version: '2.4.0',
    buildNumber: '118',
    buildSignature: '',
  );
  DevScope.configure(
    DevScopeConfig(
      talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
      environment: () => const DebugKitEnvironmentInfo(
        name: 'staging',
        baseUrl: 'https://staging.api.example.com',
      ),
      quickActions: (context, showActions) => showActions([
        DebugKitQuickAction(
          label: 'Log in as test user',
          icon: Icons.person_outline,
          onTap: (_) async {},
        ),
        DebugKitQuickAction(
          label: 'Reset onboarding',
          icon: Icons.restart_alt,
          onTap: (_) async {},
        ),
      ]),
      routeStack: () => const ['/home', '/wallet', '/transfers/new'],
      featureFlags: const [
        DebugFeatureFlag(
          key: 'new_checkout',
          title: 'New checkout',
          description: 'The redesigned payment flow.',
          defaultValue: false,
        ),
        DebugFeatureFlag(
          key: 'cashback_banner',
          title: 'Cashback banner',
          defaultValue: true,
        ),
      ],
      opensOnShake: false,
    ),
  );
  DebugFeatureFlags.instance.setOverride('new_checkout', true);
  _seedLogs();
  _seedNetwork();
  _seedChaos();
  _seedState();
  _seedTimeline();
  DebugCrashStore.instance.add(
    DebugCrash(
      id: 'crash-1',
      at: _now.subtract(const Duration(minutes: 4)),
      source: DebugCrashSource.flutter,
      errorType: 'RangeError',
      message:
          'RangeError (index): Invalid value: Not in inclusive range '
          '0..2: 3',
      stackTrace:
          '#0      List.[] (dart:core-patch/growable_array.dart)\n'
          '#1      TransactionsList.build '
          '(package:demo_wallet/transactions/transactions_list.dart:48)',
      routeLocation: '/transactions',
      timelineLines: const [
        '09:36:58 screen /wallet',
        '09:37:02 tap See all',
        '09:37:02 screen /transactions',
      ],
    ),
  );
  await DevMocks.instance.configure(
    const DevMockConfig(
      source: DevMockSource.map(_demoMocks),
      enabledByDefault: true,
      initialScenario: 'new_user',
    ),
  );
  DevMocks.instance.forceResponse('transfers.create', 'insufficient_funds');
}

void _seedLogs() {
  DevScope.talker
    ..info('App started (staging)')
    ..debug('Remote config: 14 values fetched')
    ..info('User signed in')
    ..warning('Offers cache is stale (2 h); refreshing')
    ..error(
      'Offers failed to load',
      const HttpException('500 Internal Server Error'),
      StackTrace.empty,
    )
    ..info('Transfer created: tr_81723');
}

void _seedNetwork() {
  var now = _now.subtract(const Duration(minutes: 3));
  var screen = '/home';
  final recorder = DebugNetworkRecorder.forTest(
    networkLog: DebugNetworkLog.instance,
    timeline: DebugTimeline.instance,
    clock: () => now,
    currentScreen: () => screen,
  );

  int call(
    String method,
    String path, {
    Map<String, dynamic> headers = const {
      'accept': 'application/json',
      'authorization': 'Bearer eyJhbGciOiJIUzI1NiJ9.demo.signature',
      'x-request-id': 'b1f4c2a0-77de-4c5e-9d1a-3e0f5a6c9b21',
    },
    Object? body,
    int? status,
    Object? response,
    Object? error,
    int milliseconds = 120,
    String? injectedFault,
    String? mock,
  }) {
    final id = recorder.start(
      method: method,
      url: Uri.parse('https://staging.api.example.com$path'),
      headers: headers,
      body: body,
    );
    now = now.add(Duration(milliseconds: milliseconds));
    recorder.complete(
      id,
      statusCode: status,
      headers: const {'content-type': 'application/json; charset=utf-8'},
      body: response,
      error: error,
      injectedFault: injectedFault,
      mock: mock,
    );
    now = now.add(const Duration(seconds: 4));
    return id;
  }

  call(
    'GET',
    '/v1/profile',
    status: 200,
    response: '{"id":"u_1042","name":"Sara Ahmed","tier":"gold"}',
    milliseconds: 184,
  );
  call(
    'GET',
    '/v1/wallet/balance',
    status: 200,
    response: '{"balance":1250000,"currency":"IQD"}',
    milliseconds: 3,
    mock: 'wallet.balance › ok',
  );
  call(
    'GET',
    '/v1/offers',
    status: 500,
    response: '{"error":"internal"}',
    milliseconds: 612,
    injectedFault: '500',
  );
  screen = '/transfers/new';
  call(
    'POST',
    '/v1/auth/refresh',
    body: '{"refreshToken":"rt_9f8a7b6c5d4e3f2a1b0c"}',
    status: 200,
    response: '{"accessToken":"eyJhbGciOiJIUzI1NiJ9.new","expiresIn":900}',
    milliseconds: 96,
  );
  _transferCallId = call(
    'POST',
    '/v1/transfers',
    body:
        '{"amount":25000,"currency":"IQD","toAccount":"IQ98NBIQ8501234567'
        '89012","note":"Dinner","pin":"4321"}',
    status: 201,
    response:
        '{"id":"tr_81723","status":"pending","fee":250,'
        '"createdAt":"2026-12-22T09:40:12Z"}',
    milliseconds: 341,
  );
  call(
    'GET',
    '/v1/transactions?page=1',
    error:
        'DioException [connection timeout]: the request took longer '
        'than 0:00:30',
    milliseconds: 30000,
    injectedFault: 'Timeout',
  );
  call(
    'GET',
    '/v1/notifications',
    status: 401,
    response: '{"error":"unauthorized"}',
    milliseconds: 77,
  );
}

void _seedChaos() {
  DebugNetworkChaos.instance
    ..setLatency(const Duration(milliseconds: 600))
    ..addRule(path: '/v1/offers', fault: DebugNetworkFault.serverError)
    ..addRule(path: '/v1/transactions', fault: DebugNetworkFault.timeout)
    ..addMockRule(
      path: '/v1/promo/banner',
      body: '{"title":"Weekend cashback"}',
    );
}

void _seedState() {
  DebugStateLog.instance
    ..recordValue(
      #session,
      label: 'SessionCubit',
      value: 'SessionState.signedIn(user: u_1042)',
    )
    ..recordValue(
      #cart,
      label: 'walletProvider',
      value: 'WalletState(balance: 1250000, currency: IQD)',
    )
    ..recordError(
      #offers,
      label: 'OffersBloc',
      error: 'DioException: 500 Internal Server Error',
    );
}

void _seedTimeline() {
  DebugTimeline.instance
    ..record(DebugTimelineEventKind.screen, '/wallet')
    ..record(DebugTimelineEventKind.tap, 'Send')
    ..record(DebugTimelineEventKind.screen, '/transfers/new');
}

/// A made-up wallet API for the Mocks tool.
const Map<String, String> _demoMocks = {
  'dev_mocks.yaml': '''
version: 1
name: Demo wallet
unmatched: passthrough
''',
  'endpoints/wallet/balance.yaml': '''
request: {method: GET, path: /v1/wallet/balance}
responses:
  - name: ok
    body: {balance: 1250000, currency: IQD}
  - name: empty
    body: {balance: 0, currency: IQD}
  - name: server_error
    status: 500
    body: {error: internal}
''',
  'endpoints/transfers/create.yaml': '''
request: {method: POST, path: /v1/transfers}
responses:
  - name: created
    status: 201
    body: {id: tr_81723, status: pending}
  - name: insufficient_funds
    status: 422
    body: {error: insufficient_funds}
  - name: timeout
    fault: timeout
''',
  'endpoints/offers/list.yaml': '''
request: {method: GET, path: /v1/offers}
responses:
  - name: ok
    body:
      items:
        - {id: 1, title: Weekend cashback}
  - name: none
    body: {items: []}
''',
  'scenarios/new_user.yaml': '''
name: New user
description: Empty wallet and no offers yet.
force:
  "GET /v1/wallet/balance": empty
  "GET /v1/offers": none
''',
  'scenarios/server_down.yaml': '''
name: Server down
description: Balance and offers answer 500.
force:
  "GET /v1/wallet/balance": server_error
''',
};

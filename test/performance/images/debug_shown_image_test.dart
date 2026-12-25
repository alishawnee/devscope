import 'dart:io';
import 'dart:ui' as ui;

import 'package:devscope/devscope.dart';
import 'package:devscope/src/performance/images/debug_images_screen.dart';
import 'package:devscope/src/performance/images/debug_shown_image.dart';
import 'package:devscope/src/ui/debug_kit_route.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late ui.Image photo;

  Future<void> createPhoto(WidgetTester tester) async {
    photo = (await tester.runAsync(
      () => createTestImage(width: 1000, height: 500, cache: false),
    ))!;
    addTearDown(photo.dispose);
    addTearDown(imageCache.clear);
    addTearDown(imageCache.clearLiveImages);
  }

  Future<List<DebugShownImage>> look(
    WidgetTester tester,
    Widget child, {
    double devicePixelRatio = 2,
  }) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Align(alignment: Alignment.topLeft, child: child),
      ),
    );
    await tester.pump();
    final found = await findDebugShownImages(
      devicePixelRatio: devicePixelRatio,
    );
    addTearDown(() {
      for (final image in found) {
        image.dispose();
      }
    });
    return found;
  }

  testWidgets('should say how large an image is, and how large it is shown', (
    tester,
  ) async {
    // Arrange
    await createPhoto(tester);

    // Act
    final found = await look(
      tester,
      Image(image: _PhotoProvider(photo, 'photo'), width: 100, height: 50),
    );

    // Assert
    final image = found.single;
    expect((image.preview.width, image.preview.height), (1000, 500));
    expect(image.bytes, 2000000);
    expect((image.neededWidth, image.neededHeight), (200, 100));
    expect(image.wastedBytes, 2000000 - 80000);
    expect(image.isOversized, isTrue);
    expect(image.source, contains('photo'));
    expect(image.resize, DebugImageResize.cacheWidth);
  });

  testWidgets('should name the width CachedNetworkImage takes', (tester) async {
    // Arrange
    await createPhoto(tester);

    // Act
    final found = await look(
      tester,
      Image(
        image: _PhotoProvider(
          photo,
          'CachedNetworkImageProvider("https://a.example/b.png", scale: 1.0)',
        ),
        width: 100,
      ),
    );

    // Assert
    expect(found.single.resize.adviceFor(200), 'memCacheWidth: 200');
    expect(found.single.source, 'https://a.example/b.png');
  });

  testWidgets('should say so when the images could not be listed', (
    tester,
  ) async {
    // Arrange
    final talker = Talker(settings: TalkerSettings(useConsoleLogs: false));
    DevScope.configure(DevScopeConfig(talker: talker, opensOnShake: false));
    addTearDown(DevScope.reset);

    // Act
    await tester.pumpWidget(
      MaterialApp(
        home: DebugImagesScreen(
          findImages: ({required devicePixelRatio}) async =>
              throw StateError('no tree'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Assert
    expect(tester.takeException(), isNull);
    expect(find.textContaining('could not be listed'), findsOneWidget);
    expect(
      talker.history.map((entry) => entry.message),
      contains(contains('could not be listed')),
    );
  });

  testWidgets('should count what its fit cuts off', (tester) async {
    // Arrange
    await createPhoto(tester);

    // Act: 100 high, so 200 wide, of which 100 show.
    final found = await look(
      tester,
      Image(
        image: _PhotoProvider(photo, 'photo'),
        width: 100,
        height: 100,
        fit: BoxFit.cover,
      ),
      devicePixelRatio: 1,
    );

    // Assert
    expect(found.single.neededWidth, 200);
    expect(found.single.neededHeight, 100);
  });

  testWidgets('should list an image once, at its largest place', (
    tester,
  ) async {
    // Arrange
    await createPhoto(tester);
    final provider = _PhotoProvider(photo, 'photo');

    // Act
    final found = await look(
      tester,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image(image: provider, width: 100, height: 50),
          Image(image: provider, width: 400, height: 200),
        ],
      ),
    );

    // Assert
    expect(found.single.useCount, 2);
    expect(found.single.neededWidth, 800);
    expect(found.single.isOversized, isFalse);
  });

  testWidgets('should find the image of a decoration', (tester) async {
    // Arrange
    await createPhoto(tester);

    // Act
    final found = await look(
      tester,
      Container(
        width: 100,
        height: 50,
        decoration: BoxDecoration(
          image: DecorationImage(image: _PhotoProvider(photo, 'cover')),
        ),
      ),
    );

    // Assert
    expect(found.single.source, contains('cover'));
    expect(found.single.resize.adviceFor(200), 'ResizeImage(…, width: 200)');
    expect(found.single.neededWidth, 200);
  });

  testWidgets('should skip a broken decoration and list the others', (
    tester,
  ) async {
    // Arrange
    await createPhoto(tester);

    // Act
    final found = await look(
      tester,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 100,
            height: 50,
            decoration: BoxDecoration(
              image: DecorationImage(
                image: const _BrokenProvider(),
                onError: (_, _) {},
              ),
            ),
          ),
          Container(
            width: 100,
            height: 50,
            decoration: BoxDecoration(
              image: DecorationImage(image: _PhotoProvider(photo, 'cover')),
            ),
          ),
        ],
      ),
    );

    // Assert
    expect(found.single.source, 'cover');
  });

  testWidgets('should leave out the images of the panel', (tester) async {
    // Arrange
    await createPhoto(tester);

    // Act
    final found = await look(
      tester,
      MaterialApp(
        home: DebugPanelShell(
          child: Image(image: _PhotoProvider(photo, 'photo')),
        ),
      ),
    );

    // Assert
    expect(found, isEmpty);
  });

  testWidgets('should show the images of the page below the panel', (
    tester,
  ) async {
    // Arrange
    await createPhoto(tester);
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        home: Align(
          child: Image(
            image: _PhotoProvider(photo, 'photo'),
            width: 100,
            height: 50,
          ),
        ),
      ),
    );
    await tester.pump();

    // Act
    navigatorKey.currentState!
        .push(debugKitRoute<void>(builder: (_) => const DebugImagesScreen()))
        .ignore();
    await tester.pumpAndSettle();

    // Assert
    expect(find.text('Larger than shown'), findsOneWidget);
    expect(find.textContaining('In memory: 1000 × 500'), findsOneWidget);
    expect(find.textContaining('cacheWidth: 300 saves'), findsOneWidget);
  });

  group('describeDebugImageSource names an image', () {
    test('should mask the secrets of its link', () {
      // Act
      final source = describeDebugImageSource(
        const NetworkImage('https://cdn.example.com/a.png?token=abc123'),
      );

      // Assert
      expect(source, contains('cdn.example.com/a.png'));
      expect(source, isNot(contains('abc123')));
    });

    test('should name an asset, under a resize too', () {
      expect(
        describeDebugImageSource(
          const ResizeImage(AssetImage('images/logo.png'), width: 10),
        ),
        'images/logo.png',
      );
    });

    test('should give the size of a file in memory', () {
      expect(
        describeDebugImageSource(MemoryImage(Uint8List(2048))),
        'In memory (2 KB file)',
      );
    });

    test('should name a file without its folders', () {
      expect(
        describeDebugImageSource(FileImage(File('/data/user/0/app/cat.jpg'))),
        'cat.jpg',
      );
    });

    test('should find the link another provider writes in its text', () {
      expect(
        describeDebugImageSource(const _LinkProvider()),
        'https://cdn.example.com/b.png',
      );
    });
  });
}

/// Gives [photo] at once.
class _PhotoProvider extends ImageProvider<_PhotoProvider> {
  const _PhotoProvider(this.photo, this.name);

  final ui.Image photo;
  final String name;

  @override
  Future<_PhotoProvider> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    _PhotoProvider key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(
    SynchronousFuture(ImageInfo(image: photo.clone())),
  );

  @override
  String toString() => name;
}

/// Fails to name its image.
class _BrokenProvider extends ImageProvider<_BrokenProvider> {
  const _BrokenProvider();

  @override
  Future<_BrokenProvider> obtainKey(ImageConfiguration configuration) =>
      Future.error(StateError('no such image'));
}

class _LinkProvider extends ImageProvider<_LinkProvider> {
  const _LinkProvider();

  @override
  Future<_LinkProvider> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  String toString() =>
      'CachedNetworkImageProvider("https://cdn.example.com/b.png", scale: 1.0)';
}

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:devscope/src/deep_links/debug_deep_link.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';
import 'package:devscope/src/ui/debug_kit_route.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// How the app decodes an image at a given width.
enum DebugImageResize {
  /// `Image.network`, `Image.asset` and the like.
  cacheWidth,

  /// `CachedNetworkImage`.
  memCacheWidth,

  /// The image of a decoration.
  resizeImage,

  /// The app decoded it itself.
  codec;

  /// The change that decodes it [width] pixels wide.
  String adviceFor(int width) => switch (this) {
    cacheWidth => 'cacheWidth: $width',
    memCacheWidth => 'memCacheWidth: $width',
    resizeImage => 'ResizeImage(…, width: $width)',
    codec => 'Decoding it $width pixels wide',
  };
}

/// An image on the app's open pages: how large it is in memory, and how
/// large it is shown.
class DebugShownImage {
  DebugShownImage({
    required this.source,
    required this.preview,
    required this.neededWidth,
    required this.neededHeight,
    this.resize = DebugImageResize.cacheWidth,
    this.useCount = 1,
  });

  /// Its link, masked, or its asset or file name.
  final String source;

  /// Shares the app's own decoded image. Owned by this: [dispose] it.
  final ui.Image preview;

  /// The pixels the largest place that shows it needs, the parts cut off by
  /// its fit included; 0 when it has no size there yet.
  final double neededWidth;
  final double neededHeight;

  final DebugImageResize resize;

  /// How many places show it.
  final int useCount;

  /// Four bytes a pixel, whatever the size of the file.
  int get bytes => preview.width * preview.height * 4;

  /// What decoding it at the size it is shown would save.
  int get wastedBytes => neededWidth <= 0
      ? 0
      : math.max(0, bytes - (neededWidth * neededHeight * 4).ceil());

  /// Worth fixing: twice the pixels it needs, and half a megabyte more.
  bool get isOversized => wastedBytes * 2 > bytes && wastedBytes > 512 * 1024;

  void dispose() => preview.dispose();
}

/// Every image of the app's widgets now, the heaviest first: `Image` (so
/// `cached_network_image` too), `RawImage`, and the image of a decoration.
/// The pages below the open one count: they are in memory. The panel's own
/// are left out, and so is one not loaded yet.
///
/// Reads the widget tree, so it works in QA builds. The caller disposes
/// what it gets.
Future<List<DebugShownImage>> findDebugShownImages({
  required double devicePixelRatio,
}) async {
  final found = <DebugShownImage>[];
  final decorations = <({DecorationImage image, Size size})>[];

  void add(
    String source,
    ui.Image image,
    Size needed,
    DebugImageResize resize,
  ) {
    final ui.Image preview;
    try {
      preview = image.clone();
    } on StateError {
      // Freed by the app already. Not `debugDisposed`, which throws outside
      // debug builds.
      return;
    }
    final sameAt = found.indexWhere(
      (other) => other.source == source && other.preview.isCloneOf(preview),
    );
    final same = sameAt < 0 ? null : found.removeAt(sameAt);
    same?.dispose();
    found.add(
      DebugShownImage(
        source: source,
        preview: preview,
        neededWidth: math.max(needed.width, same?.neededWidth ?? 0),
        neededHeight: math.max(needed.height, same?.neededHeight ?? 0),
        resize: same?.resize ?? resize,
        useCount: (same?.useCount ?? 0) + 1,
      ),
    );
  }

  final stack = <({Element element, ImageProvider? provider})>[
    if (WidgetsBinding.instance.rootElement case final root?)
      (element: root, provider: null),
  ];
  while (stack.isNotEmpty) {
    final (:element, :provider) = stack.removeLast();
    var childProvider = provider;
    switch (element.widget) {
      case DebugPanelShell():
        continue;
      case Image(:final image):
        childProvider = image;
      case RawImage(:final image?, :final scale, :final fit):
        add(
          provider == null
              ? '(drawn by the app)'
              : describeDebugImageSource(provider),
          image,
          _neededPixels(
            imageSize: Size(image.width / scale, image.height / scale),
            boxSize: _sizeOf(element),
            fit: fit,
            devicePixelRatio: devicePixelRatio,
          ),
          _resizeOf(provider),
        );
      case DecoratedBox(:final decoration) || Ink(:final decoration?):
        final image = switch (decoration) {
          BoxDecoration(:final image) => image,
          ShapeDecoration(:final image) => image,
          _ => null,
        };
        if (image != null) {
          decorations.add((image: image, size: _sizeOf(element)));
        }
      default:
        break;
    }
    element.visitChildren(
      (child) => stack.add((element: child, provider: childProvider)),
    );
  }

  final configuration = ImageConfiguration(
    bundle: rootBundle,
    devicePixelRatio: devicePixelRatio,
  );
  for (final (:image, :size) in decorations) {
    final info = await _loadedImage(image.image, configuration);
    if (info == null) continue;
    add(
      describeDebugImageSource(image.image),
      info.image,
      _neededPixels(
        imageSize: Size(
          info.image.width / info.scale,
          info.image.height / info.scale,
        ),
        boxSize: size,
        fit: image.fit,
        devicePixelRatio: devicePixelRatio,
      ),
      DebugImageResize.resizeImage,
    );
    info.dispose();
  }
  return found..sort((a, b) => b.bytes.compareTo(a.bytes));
}

DebugImageResize _resizeOf(ImageProvider? provider) => switch (provider) {
  null => DebugImageResize.codec,
  ResizeImage(:final imageProvider) => _resizeOf(imageProvider),
  _ when '$provider'.startsWith('CachedNetworkImageProvider') =>
    DebugImageResize.memCacheWidth,
  _ => DebugImageResize.cacheWidth,
};

Size _sizeOf(Element element) => switch (element.renderObject) {
  final RenderBox box when box.hasSize => box.size,
  _ => Size.zero,
};

/// The pixels the whole image takes on screen, drawn with [fit] in a box of
/// [boxSize].
Size _neededPixels({
  required Size imageSize,
  required Size boxSize,
  required BoxFit? fit,
  required double devicePixelRatio,
}) {
  if (imageSize.isEmpty || boxSize.isEmpty) return Size.zero;
  final FittedSizes(:source, :destination) = applyBoxFit(
    fit ?? BoxFit.scaleDown,
    imageSize,
    boxSize,
  );
  if (source.isEmpty) return Size.zero;
  return Size(
    imageSize.width * destination.width / source.width * devicePixelRatio,
    imageSize.height * destination.height / source.height * devicePixelRatio,
  );
}

/// The image of [provider] when it is in memory; never loads it.
Future<ImageInfo?> _loadedImage(
  ImageProvider provider,
  ImageConfiguration configuration,
) async {
  // Flutter never answers for a provider that fails to name its image: the
  // error is then the answer.
  final failed = Completer<ImageCacheStatus?>();
  final status = await Future.any([
    provider.obtainCacheStatus(
      configuration: configuration,
      handleError: (_, _) {
        if (!failed.isCompleted) failed.complete();
      },
    ),
    failed.future,
  ]);
  if (status == null || !status.tracked || status.pending) return null;
  ImageInfo? loaded;
  final listener = ImageStreamListener((info, _) {
    loaded?.dispose();
    loaded = info;
  }, onError: (_, _) {});
  // One in memory is given at once.
  final stream = provider.resolve(configuration)..addListener(listener);
  await Future<void>.value();
  stream.removeListener(listener);
  return loaded;
}

/// [provider] by its link, masked, or its asset or file name.
String describeDebugImageSource(ImageProvider provider) {
  switch (provider) {
    case ResizeImage(:final imageProvider):
      return describeDebugImageSource(imageProvider);
    case AssetBundleImageProvider():
      return switch (provider) {
        AssetImage(:final keyName) => keyName,
        ExactAssetImage(:final keyName) => keyName,
        _ => '${provider.runtimeType}',
      };
    case MemoryImage(:final bytes):
      return 'In memory (${(bytes.length / 1024).ceil()} KB file)';
    case NetworkImage(:final url):
      return _maskedLink(url);
    default:
      final text = '$provider';
      // Others, such as cached_network_image's, write it in their text.
      final link = RegExp(r'''https?://[^\s"']+''').stringMatch(text);
      if (link != null) return _maskedLink(link);
      final path = RegExp(r'^FileImage\("(.+)", scale').firstMatch(text);
      return SensitiveDataRedactor.standard.truncateAndMask(
        path == null ? text : path.group(1)!.split(RegExp(r'[/\\]')).last,
      );
  }
}

String _maskedLink(String text) {
  final link = Uri.tryParse(text);
  return link == null
      ? SensitiveDataRedactor.standard.truncateAndMask(text)
      : maskedDebugDeepLink(link);
}

import 'dart:async';

import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/performance/images/debug_shown_image.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';
import 'package:devscope/src/ui/debug_dark_mode_while_open.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_section_card.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// The images on the app's open pages, the heaviest first, with the size to
/// decode each at when it is much larger than shown.
class DebugImagesScreen extends StatefulWidget {
  const DebugImagesScreen({super.key, this.findImages = findDebugShownImages});

  final Future<List<DebugShownImage>> Function({
    required double devicePixelRatio,
  })
  findImages;

  @override
  State<DebugImagesScreen> createState() => _DebugImagesScreenState();
}

class _DebugImagesScreenState extends State<DebugImagesScreen>
    with DebugDarkModeWhileOpen {
  /// Null until the first look.
  List<DebugShownImage>? images;
  bool hasFailed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(look()));
  }

  @override
  void dispose() {
    disposeAll(images);
    super.dispose();
  }

  static void disposeAll(List<DebugShownImage>? images) {
    for (final image in images ?? const <DebugShownImage>[]) {
      image.dispose();
    }
  }

  Future<void> look() async {
    if (!mounted) return;
    final List<DebugShownImage> found;
    try {
      found = await widget.findImages(
        devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
      );
    } catch (error, stackTrace) {
      DebugKitRuntime.talker.warning(
        'Performance: the images could not be listed',
        SensitiveDataRedactor.standard.truncateAndMask('$error'),
        stackTrace,
      );
      if (mounted) setState(() => hasFailed = true);
      return;
    }
    if (!mounted) {
      disposeAll(found);
      return;
    }
    final previous = images;
    setState(() {
      images = found;
      hasFailed = false;
    });
    // Once the frame that still shows them is over.
    WidgetsBinding.instance.addPostFrameCallback((_) => disposeAll(previous));
  }

  @override
  Widget build(BuildContext context) {
    final images = this.images;
    return DkPanelPage(
      title: const DkText('Images', style: DkTextStyle.titleLg),
      actions: [
        DkIconButton.sm(
          icon: Icons.refresh,
          tooltip: 'Look again',
          iconColor: DkColors.white,
          onPressed: look,
        ),
      ],
      body: hasFailed
          ? Padding(
              padding: DkSpacing.space4.allInsets,
              child: const DkText(
                'The images could not be listed (the Logs say why).',
                color: DkTextColor.error,
                style: DkTextStyle.bodyMedium,
              ),
            )
          : images == null
          ? const SizedBox.shrink()
          : ListView.separated(
              padding: DkSpacing.space4.allInsets,
              itemCount: images.length + 1,
              separatorBuilder: (_, _) => DkSpacing.verticalSpaceMd,
              itemBuilder: (context, index) => index == 0
                  ? _summary(images)
                  : _DebugImageCard(image: images[index - 1]),
            ),
    );
  }

  static Widget _summary(List<DebugShownImage> images) {
    if (images.isEmpty) {
      return const DkText(
        'No image on the open pages. Open the panel from a page that shows '
        'some.',
        style: DkTextStyle.caption,
      );
    }
    var bytes = 0;
    var wastedBytes = 0;
    for (final image in images) {
      bytes += image.bytes;
      if (image.isOversized) wastedBytes += image.wastedBytes;
    }
    return DkText(
      [
        '${images.length} on the open pages, ${debugImageMegabytes(bytes)} in '
            'memory.',
        if (wastedBytes > 0)
          '${debugImageMegabytes(wastedBytes)} of it is wasted on images '
              'much larger than shown.',
        'An image takes the same memory however small its file is.',
      ].join(' '),
      style: DkTextStyle.caption,
    );
  }
}

/// `45.8 MB`.
String debugImageMegabytes(int bytes) =>
    '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';

class _DebugImageCard extends StatelessWidget {
  const _DebugImageCard({required this.image});

  final DebugShownImage image;

  @override
  Widget build(BuildContext context) {
    final neededWidth = image.neededWidth.ceil();
    final neededHeight = image.neededHeight.ceil();
    return DebugSectionCard(
      title: image.isOversized ? 'Larger than shown' : 'Right size',
      icon: image.isOversized ? Icons.warning_amber_outlined : Icons.image,
      iconColor: image.isOversized ? DkColors.warning : DkColors.info,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox.square(
            dimension: DkSpacing.space16,
            child: RawImage(image: image.preview, fit: BoxFit.contain),
          ),
          DkSpacing.horizontalSpaceMd,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DkText(
                  image.source,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: DkTextStyle.bodyMedium,
                ),
                DkText(
                  [
                    'In memory: ${image.preview.width} × '
                        '${image.preview.height}, '
                        '${debugImageMegabytes(image.bytes)}',
                    if (neededWidth > 0)
                      'Shown at: $neededWidth × $neededHeight pixels',
                    if (image.useCount > 1) 'In ${image.useCount} places',
                  ].join('\n'),
                  color: DkTextColor.tertiary,
                  style: DkTextStyle.caption,
                ),
                if (image.isOversized)
                  DkText(
                    '${image.resize.adviceFor(neededWidth)} saves '
                    '${debugImageMegabytes(image.wastedBytes)}',
                    color: DkTextColor.warning,
                    style: DkTextStyle.caption,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

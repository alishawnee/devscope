import 'dart:math' as math;
import 'dart:typed_data';

/// The pixels to encode as one frame of a GIF: [pixels] are RGBA rows, drawn
/// over [previous] (null for the first frame), both of [width] × [height].
typedef DebugGifPixels = ({
  Uint8List pixels,
  Uint8List? previous,
  int width,
  int height,
});

/// One encoded frame: the part of the picture that changed.
class DebugGifFrame {
  const DebugGifFrame({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    required this.palette,
    required this.codeSize,
    required this.data,
  });

  final int left;
  final int top;
  final int width;
  final int height;

  /// Red, green and blue of each color; a power of two of them.
  final Uint8List palette;

  /// How many bits a color's number takes.
  final int codeSize;

  /// The pixels, LZW-compressed.
  final Uint8List data;

  int get byteCount => palette.length + data.length;
}

/// Encodes one frame, or null when nothing changed since the previous one.
///
/// Slow (tens of milliseconds for a phone's screen): run it in an isolate.
DebugGifFrame? encodeDebugGifFrame(DebugGifPixels frame) {
  final area = _changedArea(frame);
  if (area == null) return null;
  final (:left, :top, :right, :bottom) = area;
  final width = right - left;
  final height = bottom - top;

  // Colors are told apart by the top six bits of each channel: enough to
  // keep a white card on a nearly white page.
  final bins = Int32List(width * height);
  final counts = Int32List(1 << 18);
  final reds = Float64List(1 << 18);
  final greens = Float64List(1 << 18);
  final blues = Float64List(1 << 18);
  final usedBins = <int>[];
  final pixels = frame.pixels;
  var index = 0;
  for (var y = top; y < bottom; y++) {
    var offset = (y * frame.width + left) * 4;
    for (var x = left; x < right; x++) {
      final red = pixels[offset];
      final green = pixels[offset + 1];
      final blue = pixels[offset + 2];
      final bin = (red >> 2) << 12 | (green >> 2) << 6 | blue >> 2;
      if (counts[bin]++ == 0) usedBins.add(bin);
      reds[bin] += red;
      greens[bin] += green;
      blues[bin] += blue;
      bins[index++] = bin;
      offset += 4;
    }
  }

  final groups = _colorGroups(usedBins, counts, bins.length);
  var codeSize = 2;
  while (1 << codeSize < groups.length) {
    codeSize++;
  }
  final palette = Uint8List(3 << codeSize);
  final colorOfBin = Uint8List(1 << 18);
  for (final (color, group) in groups.indexed) {
    var count = 0;
    var red = 0.0;
    var green = 0.0;
    var blue = 0.0;
    for (final bin in group) {
      colorOfBin[bin] = color;
      count += counts[bin];
      red += reds[bin];
      green += greens[bin];
      blue += blues[bin];
    }
    palette[color * 3] = (red / count).round();
    palette[color * 3 + 1] = (green / count).round();
    palette[color * 3 + 2] = (blue / count).round();
  }

  return DebugGifFrame(
    left: left,
    top: top,
    width: width,
    height: height,
    palette: palette,
    codeSize: codeSize,
    data: _compress(bins, colorOfBin, codeSize),
  );
}

/// The smallest rectangle around every changed pixel; null when none did.
({int left, int top, int right, int bottom})? _changedArea(
  DebugGifPixels frame,
) {
  final (:pixels, :previous, :width, :height) = frame;
  if (previous == null || previous.length != pixels.length) {
    return (left: 0, top: 0, right: width, bottom: height);
  }
  var left = width;
  var right = 0;
  var top = height;
  var bottom = 0;
  var offset = 0;
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++, offset += 4) {
      if (pixels[offset] == previous[offset] &&
          pixels[offset + 1] == previous[offset + 1] &&
          pixels[offset + 2] == previous[offset + 2]) {
        continue;
      }
      if (x < left) left = x;
      if (x >= right) right = x + 1;
      if (y < top) top = y;
      bottom = y + 1;
    }
  }
  return right == 0
      ? null
      : (left: left, top: top, right: right, bottom: bottom);
}

/// [usedBins] in at most 256 groups, each one color of the palette. The bins
/// that fill a part of the picture (a screen's backgrounds and texts) keep a
/// color of their own; the others are split where they differ most (median
/// cut).
List<List<int>> _colorGroups(
  List<int> usedBins,
  Int32List counts,
  int pixelCount,
) {
  if (usedBins.length <= 256) {
    return [
      for (final bin in usedBins) [bin],
    ];
  }
  final sorted = [...usedBins]..sort((a, b) => counts[b].compareTo(counts[a]));
  final ownColors = [
    for (final bin in sorted.take(128))
      if (counts[bin] * 500 > pixelCount) bin,
  ];
  final boxes = [_ColorBox(sorted.sublist(ownColors.length), counts)];
  while (boxes.length < 256 - ownColors.length) {
    var widest = boxes.first;
    for (final box in boxes) {
      if (box.weight > widest.weight) widest = box;
    }
    if (widest.weight == 0) break;
    boxes.remove(widest);
    boxes.addAll(widest.split());
  }
  return [
    for (final bin in ownColors) [bin],
    for (final box in boxes) box.bins,
  ];
}

class _ColorBox {
  _ColorBox(this.bins, this.counts) {
    var pixelCount = 0;
    for (final bin in bins) {
      pixelCount += counts[bin];
    }
    this.pixelCount = pixelCount;
    var range = 0;
    for (final channelShift in const [12, 6, 0]) {
      var low = 63;
      var high = 0;
      for (final bin in bins) {
        final value = bin >> channelShift & 63;
        low = math.min(low, value);
        high = math.max(high, value);
      }
      if (high - low > range) {
        range = high - low;
        shift = channelShift;
      }
    }
    // The range counts more than the pixels: a small icon keeps its color.
    weight = range * range * math.sqrt(pixelCount);
  }

  final List<int> bins;
  final Int32List counts;
  late final int pixelCount;

  /// Of the channel its colors differ most in.
  int shift = 0;

  /// 0 for a single color, which cannot be split.
  late final double weight;

  List<_ColorBox> split() {
    bins.sort((a, b) => (a >> shift & 63).compareTo(b >> shift & 63));
    var seen = 0;
    var middle = 0;
    while (middle < bins.length - 1 && seen * 2 < pixelCount) {
      seen += counts[bins[middle++]];
    }
    return [
      _ColorBox(bins.sublist(0, middle), counts),
      _ColorBox(bins.sublist(middle), counts),
    ];
  }
}

/// GIF's LZW: runs of colors already seen become one code, of a size that
/// grows with the number of codes.
Uint8List _compress(Int32List bins, Uint8List colorOfBin, int codeSize) {
  const maxCode = 4096;
  const tableSize = 1 << 14;
  final clearCode = 1 << codeSize;
  final keys = Int32List(tableSize);
  final codes = Int32List(tableSize);
  final bytes = BytesBuilder(copy: false);
  var chunk = Uint8List(1 << 14);
  var chunkLength = 0;
  var bits = 0;
  var bitCount = 0;
  var width = codeSize + 1;
  var nextCode = clearCode + 2;

  void write(int code) {
    bits |= code << bitCount;
    bitCount += width;
    while (bitCount >= 8) {
      if (chunkLength == chunk.length) {
        bytes.add(chunk);
        chunk = Uint8List(1 << 14);
        chunkLength = 0;
      }
      chunk[chunkLength++] = bits & 0xFF;
      bits >>= 8;
      bitCount -= 8;
    }
  }

  write(clearCode);
  var prefix = colorOfBin[bins[0]];
  for (var index = 1; index < bins.length; index++) {
    final color = colorOfBin[bins[index]];
    // 0 marks a free slot.
    final key = (prefix << 8 | color) + 1;
    var slot = (color << 6 ^ prefix) & (tableSize - 1);
    while (keys[slot] != 0 && keys[slot] != key) {
      slot = (slot + 1) & (tableSize - 1);
    }
    if (keys[slot] == key) {
      prefix = codes[slot];
      continue;
    }
    write(prefix);
    if (nextCode < maxCode) {
      keys[slot] = key;
      codes[slot] = nextCode;
      if (nextCode == 1 << width) width++;
      nextCode++;
    } else {
      write(clearCode);
      keys.fillRange(0, tableSize, 0);
      width = codeSize + 1;
      nextCode = clearCode + 2;
    }
    prefix = color;
  }
  write(prefix);
  write(clearCode + 1);
  // The bits left of the last byte.
  if (bitCount > 0) {
    bitCount = 8;
    if (chunkLength == chunk.length) {
      bytes.add(chunk);
      chunk = Uint8List(1);
      chunkLength = 0;
    }
    chunk[chunkLength++] = bits & 0xFF;
  }
  bytes.add(Uint8List.sublistView(chunk, 0, chunkLength));
  return bytes.takeBytes();
}

/// The GIF file of [frames], each shown from its time until the next one's,
/// the last one until [end]. It plays again and again.
Uint8List buildDebugGif({
  required int width,
  required int height,
  required List<({DebugGifFrame frame, Duration at})> frames,
  required Duration end,
}) {
  final bytes = BytesBuilder();
  void writeShort(int value) => bytes
    ..addByte(value & 0xFF)
    ..addByte(value >> 8 & 0xFF);

  bytes.add('GIF89a'.codeUnits);
  writeShort(width);
  writeShort(height);
  bytes
    ..add(const [0x70, 0, 0])
    ..add(const [0x21, 0xFF, 0x0B])
    ..add('NETSCAPE2.0'.codeUnits)
    ..add(const [3, 1, 0, 0, 0]);

  for (final (index, (:frame, :at)) in frames.indexed) {
    final next = index + 1 < frames.length ? frames[index + 1].at : end;
    // In hundredths of a second. Browsers slow down a frame under 2 of them.
    final delay = ((next - at).inMilliseconds / 10).round().clamp(2, 0xFFFF);
    bytes.add(const [0x21, 0xF9, 4, 0x04]);
    writeShort(delay);
    bytes.add(const [0, 0, 0x2C]);
    writeShort(frame.left);
    writeShort(frame.top);
    writeShort(frame.width);
    writeShort(frame.height);
    bytes
      ..addByte(0x80 | frame.codeSize - 1)
      ..add(frame.palette)
      ..addByte(frame.codeSize);
    for (var start = 0; start < frame.data.length; start += 255) {
      final length = math.min(255, frame.data.length - start);
      bytes
        ..addByte(length)
        ..add(Uint8List.sublistView(frame.data, start, start + length));
    }
    bytes.addByte(0);
  }
  bytes.addByte(0x3B);
  return bytes.takeBytes();
}

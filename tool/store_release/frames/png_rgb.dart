/// A 24-bit PNG writer (colour type 2: red, green, blue, no alpha), the format
/// Google Play asks for in "JPEG or 24-bit PNG (no alpha)". Flutter's own
/// encoder writes RGBA, so the pixels are packed and written here.
library;

import 'dart:io';
import 'dart:typed_data';

import 'frame_rules.dart';

final Uint32List _crcTable = () {
  final table = Uint32List(256);
  for (var n = 0; n < 256; n++) {
    var c = n;
    for (var k = 0; k < 8; k++) {
      c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
    }
    table[n] = c;
  }
  return table;
}();

/// The CRC-32 that PNG puts after every chunk.
int crc32(List<int> bytes) {
  var c = 0xFFFFFFFF;
  for (final b in bytes) {
    c = _crcTable[(c ^ b) & 0xFF] ^ (c >> 8);
  }
  return (c ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}

const List<int> _signature = [137, 80, 78, 71, 13, 10, 26, 10];

/// The most compressed data one IDAT chunk holds here (any size is allowed;
/// smaller chunks keep every one of them easy to check).
const int _idatSize = 1 << 20;

void _chunk(BytesBuilder out, String type, List<int> data) {
  final length = ByteData(4)..setUint32(0, data.length);
  final body = Uint8List(4 + data.length)
    ..setRange(0, 4, type.codeUnits)
    ..setRange(4, 4 + data.length, data);
  final crc = ByteData(4)..setUint32(0, crc32(body));
  out
    ..add(length.buffer.asUint8List())
    ..add(body)
    ..add(crc.buffer.asUint8List());
}

/// A PNG of [width] x [height] pixels from packed RGB ([rgb] has
/// 3 x width x height bytes, row by row). 8 bits a channel, no alpha, no
/// interlace, rows stored unfiltered.
Uint8List encodePngRgb(int width, int height, Uint8List rgb) {
  if (width <= 0 || height <= 0) {
    throw ArgumentError('the picture needs a size, got $width x $height');
  }
  if (rgb.length != width * height * 3) {
    throw ArgumentError(
      'expected ${width * height * 3} bytes for $width x $height RGB pixels, '
      'got ${rgb.length}',
    );
  }
  final stride = width * 3;
  final raw = Uint8List(height * (1 + stride));
  for (var y = 0; y < height; y++) {
    // Filter type 0 (none), then the row.
    raw.setRange(y * (1 + stride) + 1, (y + 1) * (1 + stride), rgb, y * stride);
  }
  final packed = zlib.encode(raw);

  final out = BytesBuilder()..add(_signature);
  final header = ByteData(13)
    ..setUint32(0, width)
    ..setUint32(4, height)
    ..setUint8(8, 8) // bit depth
    ..setUint8(9, 2) // colour type: truecolour, no alpha
    ..setUint8(10, 0) // compression: deflate
    ..setUint8(11, 0) // filter method
    ..setUint8(12, 0); // no interlace
  _chunk(out, 'IHDR', header.buffer.asUint8List());
  for (var at = 0; at < packed.length; at += _idatSize) {
    _chunk(
      out,
      'IDAT',
      packed.sublist(
        at,
        at + _idatSize > packed.length ? packed.length : at + _idatSize,
      ),
    );
  }
  _chunk(out, 'IEND', const []);
  return out.takeBytes();
}

/// The RGB of a [width] x [height] part of a wider RGBA image (a strip of
/// pictures), starting at column [x] of its first row. A pixel that is not
/// fully opaque is an error: it would be flattened to a wrong colour.
Uint8List cropRgbaToRgb(
  Uint8List rgba, {
  required int stripWidth,
  required int x,
  required int width,
  required int height,
}) {
  final out = Uint8List(width * height * 3);
  var to = 0;
  for (var row = 0; row < height; row++) {
    var from = (row * stripWidth + x) * 4;
    for (var col = 0; col < width; col++) {
      if (rgba[from + 3] != 255) {
        throw StoreFrameError(
          'a pixel at column ${x + col}, row $row is not opaque '
          '(alpha ${rgba[from + 3]}): the picture has a hole in its background',
        );
      }
      out[to++] = rgba[from];
      out[to++] = rgba[from + 1];
      out[to++] = rgba[from + 2];
      from += 4;
    }
  }
  return out;
}

/// What the header of a PNG says.
class PngHeader {
  const PngHeader(this.width, this.height, this.bitDepth, this.colorType);

  final int width;
  final int height;
  final int bitDepth;

  /// 2 is red, green, blue without alpha.
  final int colorType;
}

/// Reads the header of a PNG; anything that is not one is an error.
PngHeader readPngHeader(Uint8List png) {
  if (png.length < 33) {
    throw StoreFrameError('not a PNG: only ${png.length} bytes');
  }
  for (var i = 0; i < _signature.length; i++) {
    if (png[i] != _signature[i]) {
      throw StoreFrameError('not a PNG: the signature is wrong');
    }
  }
  final view = ByteData.sublistView(png);
  if (String.fromCharCodes(png.sublist(12, 16)) != 'IHDR') {
    throw StoreFrameError('not a PNG: the first chunk is not IHDR');
  }
  return PngHeader(view.getUint32(16), view.getUint32(20), png[24], png[25]);
}

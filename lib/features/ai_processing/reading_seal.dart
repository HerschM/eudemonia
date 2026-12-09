import 'dart:io';
import 'dart:math' show min;
import 'dart:typed_data';

/// The seal at the end of a kept reading file: 16 bytes that say whether the file is whole.
///
/// A file renamed into place after it was written is complete as far as the process is
/// concerned, but after a power cut or a full disk the system may hold a file of the right length
/// whose data was never written (it reads back as zeros), or one that is shorter. llama.cpp
/// does not notice a stretch of zeros inside the memory it reads, and the reply would then
/// depend on a reading that is not the model's. The seal is the length of the content (8 bytes,
/// lowest first) and a 64-bit checksum of it (8 bytes, same order); [isIntact] recomputes both.
///
/// Not a defence against someone who changes the file on purpose: the files are the app's own
/// cache, written from declared fixed texts only. Pure `dart:io`; a file is read in pieces of
/// [defaultBufferBytes], never whole.
class ReadingSeal {
  ReadingSeal._();

  /// The size of the seal.
  static const int bytes = 16;

  /// The size of the pieces a file is read in.
  static const int defaultBufferBytes = 1 << 20;

  static const int _seed = 0x243F6A8885A308D3;
  static const int _multiplier = 0x9E3779B97F4A7C15;
  static const int _finalMultiplier = 0xC2B2AE3D27D4EB4F;

  /// Appends the seal of the content of [file], which must exist. Throws [FileSystemException]
  /// when it does not or cannot be read or written; the file may then be unchanged or hold a
  /// partial seal, so the caller deletes it.
  static void apply(File file, {int bufferBytes = defaultBufferBytes}) {
    _checkBuffer(bufferBytes);
    final int length;
    final int checksum;
    final reader = file.openSync();
    try {
      length = reader.lengthSync();
      checksum = _checksum(reader, length, bufferBytes) ??
          (throw FileSystemException('The reading file ended before its length', file.path));
    } finally {
      reader.closeSync();
    }
    final seal = ByteData(bytes)
      ..setUint64(0, length, Endian.little)
      ..setUint64(8, checksum, Endian.little);
    final writer = file.openSync(mode: FileMode.append);
    try {
      writer.writeFromSync(seal.buffer.asUint8List());
    } finally {
      writer.closeSync();
    }
  }

  /// Whether [file] is a sealed file whose content is what the seal says: the length and the
  /// checksum both agree. False for a missing, unreadable, cut short, changed or unsealed file.
  static bool isIntact(File file, {int bufferBytes = defaultBufferBytes}) {
    _checkBuffer(bufferBytes);
    try {
      final reader = file.openSync();
      try {
        final total = reader.lengthSync();
        if (total < bytes) return false;
        final length = total - bytes;
        reader.setPositionSync(length);
        final trailer = Uint8List(bytes);
        if (_fill(reader, trailer, bytes) < bytes) return false;
        final seal = ByteData.sublistView(trailer);
        if (seal.getUint64(0, Endian.little) != length) return false;
        return seal.getUint64(8, Endian.little) == _checksum(reader, length, bufferBytes);
      } finally {
        reader.closeSync();
      }
    } on FileSystemException {
      return false;
    }
  }

  static void _checkBuffer(int bufferBytes) {
    if (bufferBytes <= 0 || bufferBytes % 8 != 0) {
      throw ArgumentError.value(bufferBytes, 'bufferBytes', 'must be a positive multiple of 8');
    }
  }

  /// Reads until [want] bytes are in [buffer] or the file ends; returns how many were read.
  static int _fill(RandomAccessFile file, Uint8List buffer, int want) {
    var filled = 0;
    while (filled < want) {
      final read = file.readIntoSync(buffer, filled, want);
      if (read <= 0) break;
      filled += read;
    }
    return filled;
  }

  /// The checksum of the first [length] bytes of [file], or null when the file has fewer. Eight
  /// bytes at a time, each mixed into what came before, so a changed byte, a run of zeros or two
  /// stretches that changed places all give another value. Every piece but the last is a
  /// multiple of eight bytes, so the words do not depend on [bufferBytes].
  static int? _checksum(RandomAccessFile file, int length, int bufferBytes) {
    file.setPositionSync(0);
    final buffer = Uint8List(min(bufferBytes, length == 0 ? 8 : length));
    final view = ByteData.sublistView(buffer);
    var h = _seed;
    var remaining = length;
    while (remaining > 0) {
      final want = min(remaining, buffer.length);
      if (_fill(file, buffer, want) < want) return null;
      final words = want ~/ 8;
      for (var i = 0; i < words; i++) {
        h = (h ^ view.getUint64(i * 8, Endian.little)) * _multiplier;
        h ^= h >>> 32;
      }
      final tail = want - words * 8;
      if (tail > 0) {
        // Only the last piece has a tail: its bytes and how many there are.
        var word = 0;
        for (var i = 0; i < tail; i++) {
          word |= buffer[words * 8 + i] << (8 * i);
        }
        h = (h ^ word ^ (tail << 56)) * _multiplier;
        h ^= h >>> 32;
      }
      remaining -= want;
    }
    h = (h ^ length) * _finalMultiplier;
    return h ^ (h >>> 29);
  }
}

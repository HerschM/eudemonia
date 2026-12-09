import 'dart:io';
import 'dart:typed_data';

import 'package:eudaemonia/features/ai_processing/reading_seal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('reading_seal_test'));
  tearDown(() => dir.deleteSync(recursive: true));

  /// Bytes that differ from place to place, so a moved or zeroed stretch is noticed.
  Uint8List content(int length) => Uint8List.fromList([for (var i = 0; i < length; i++) (i * 31 + i ~/ 251) & 0xff]);

  File fileOf(Uint8List bytes) => File('${dir.path}/reading')..writeAsBytesSync(bytes);

  group('applying and checking the seal', () {
    test('a sealed file is the content followed by 16 bytes, and is intact', () {
      expect(ReadingSeal.bytes, 16);
      final bytes = content(300);
      final file = fileOf(bytes);
      ReadingSeal.apply(file);
      final sealed = file.readAsBytesSync();
      expect(sealed.length, 300 + ReadingSeal.bytes);
      expect(sealed.sublist(0, 300), bytes);
      // The length of the content comes first, lowest byte first.
      expect(sealed.sublist(300, 308), [300 & 0xff, 300 >> 8, 0, 0, 0, 0, 0, 0]);
      expect(ReadingSeal.isIntact(file), isTrue);
    });

    test('the same content always gets the same seal, other content another', () {
      final a = fileOf(content(1000));
      ReadingSeal.apply(a);
      final b = File('${dir.path}/other')..writeAsBytesSync(content(1000));
      ReadingSeal.apply(b);
      expect(b.readAsBytesSync(), a.readAsBytesSync());

      final changed = content(1000)..[999] ^= 1;
      final c = File('${dir.path}/third')..writeAsBytesSync(changed);
      ReadingSeal.apply(c);
      expect(c.readAsBytesSync().sublist(1008), isNot(a.readAsBytesSync().sublist(1008)));
    });

    test('the buffer size does not change the seal, whether the length is a multiple of it or not', () {
      for (final length in [0, 1, 7, 8, 9, 63, 64, 65, 1000, 4096]) {
        final bytes = content(length);
        final reference = fileOf(bytes);
        ReadingSeal.apply(reference);
        for (final buffer in [8, 16, 24, 64, 1 << 20]) {
          final file = File('${dir.path}/b$buffer')..writeAsBytesSync(bytes);
          ReadingSeal.apply(file, bufferBytes: buffer);
          expect(file.readAsBytesSync(), reference.readAsBytesSync(), reason: 'length $length, buffer $buffer');
          expect(ReadingSeal.isIntact(file, bufferBytes: buffer), isTrue, reason: 'length $length, buffer $buffer');
        }
      }
    });

    test('a buffer that is not a positive multiple of eight is refused', () {
      final file = fileOf(content(10));
      for (final buffer in [0, -8, 7, 12]) {
        expect(() => ReadingSeal.apply(file, bufferBytes: buffer), throwsArgumentError, reason: '$buffer');
        expect(() => ReadingSeal.isIntact(file, bufferBytes: buffer), throwsArgumentError, reason: '$buffer');
      }
      expect(file.lengthSync(), 10);
    });

    test('a changed byte anywhere is noticed, in every position of a short reading', () {
      final file = fileOf(content(40));
      ReadingSeal.apply(file);
      final whole = file.readAsBytesSync();
      for (var at = 0; at < whole.length; at++) {
        final damaged = Uint8List.fromList(whole)..[at] ^= 0x01;
        file.writeAsBytesSync(damaged);
        expect(ReadingSeal.isIntact(file), isFalse, reason: 'byte $at');
      }
      file.writeAsBytesSync(whole);
      expect(ReadingSeal.isIntact(file), isTrue);
    });

    test('a missing file, an empty file and a file shorter than the seal are not intact', () {
      expect(ReadingSeal.isIntact(File('${dir.path}/missing')), isFalse);
      expect(ReadingSeal.isIntact(fileOf(Uint8List(0))), isFalse);
      expect(ReadingSeal.isIntact(fileOf(Uint8List(ReadingSeal.bytes - 1))), isFalse);
    });

    test('a file of only zeros is not intact, whatever its length', () {
      for (final length in [16, 17, 24, 1000]) {
        expect(ReadingSeal.isIntact(fileOf(Uint8List(length))), isFalse, reason: '$length');
      }
    });

    test('sealing a file that is not there fails and creates nothing', () {
      expect(() => ReadingSeal.apply(File('${dir.path}/missing')), throwsA(isA<FileSystemException>()));
      expect(dir.listSync(), isEmpty);
    });
  });
}

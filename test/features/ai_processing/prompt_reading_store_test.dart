import 'dart:io';
import 'dart:math' show max;
import 'dart:typed_data';

import 'package:eudaemonia/core/hashing/sha256.dart';
import 'package:eudaemonia/features/ai_processing/prompt_reading_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;

  setUp(() => root = Directory.systemTemp.createTempSync('prompt_readings_test'));
  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  PromptReadingStore store({String modelKey = 'model-a', int maxBytes = 1000}) =>
      PromptReadingStore(root: root.path, modelKey: modelKey, maxBytes: maxBytes);

  /// Saves a reading of [tokens] whose file is [bytes] long, its seal included (at least the seal).
  void saveBytes(PromptReadingStore s, List<int> tokens, int bytes) => s.save(
      tokens, (path) => File(path).writeAsBytesSync(Uint8List(max(0, bytes - PromptReadingStore.sealBytes))));

  /// Every file under the root, as paths relative to it, sorted.
  List<String> files() => [
        for (final f in root.listSync(recursive: true).whereType<File>()) f.path.substring(root.path.length + 1),
      ]..sort();

  void setUsed(PromptReadingStore s, List<int> tokens, Duration ago) =>
      File(s.pathOf(tokens)).setLastModifiedSync(DateTime.now().subtract(ago));

  group('naming', () {
    test('a reading lives under the root in the directory of its model key, named by the hash of its tokens', () {
      final s = store();
      // The token ids as four bytes each, lowest byte first.
      final hash = sha256Hex([1, 0, 0, 0, 2, 0, 0, 0, 0x5c, 0x50, 0x02, 0x00, 0xff, 0xff, 0xff, 0xff]);
      expect(PromptReadingStore.tokensHash([1, 2, 151644, -1]), hash);
      expect(s.pathOf([1, 2, 151644, -1]), '${root.path}/model-a/$hash.reading');
      // Checked against another implementation (Python's hashlib over struct.pack('<i', token)).
      expect(PromptReadingStore.tokensHash([1, 2, 3, -1, 151644]),
          '212eda0b6c50890d21727601d7fc438e1bb4f71909b294258ae5e4e9dd936576');
    });

    test('other tokens, also a longer or shorter list, give another name', () {
      final s = store();
      expect(s.pathOf([1, 2, 3]), isNot(s.pathOf([1, 2, 4])));
      expect(s.pathOf([1, 2, 3]), isNot(s.pathOf([1, 2])));
      expect(s.pathOf([1, 2, 3]), isNot(s.pathOf([1, 2, 3, 0])));
    });

    test('the model key names the model file, its size and time, the context, the chunk size and the build', () {
      final model = File('${root.path}/qwen3 4b.gguf')..writeAsBytesSync(Uint8List(123));
      model.setLastModifiedSync(DateTime.fromMillisecondsSinceEpoch(1764000000000));
      String key({int context = 4096, int chunk = 64, String build = '3'}) => PromptReadingStore.modelKeyFor(
          modelPath: model.path, contextSize: context, chunkTokens: chunk, buildTag: build);

      expect(key(), 'qwen3_4b.gguf-123-1764000000000-ctx4096-chunk64-build3');
      expect(key(context: 8192), isNot(key()));
      expect(key(chunk: 32), isNot(key()));
      expect(key(build: '4'), isNot(key()));
      // Never more than one path segment, whatever the build tag holds.
      expect(key(build: '../x y'), 'qwen3_4b.gguf-123-1764000000000-ctx4096-chunk64-build.._x_y');

      model.writeAsBytesSync(Uint8List(124));
      model.setLastModifiedSync(DateTime.fromMillisecondsSinceEpoch(1764000000000));
      expect(key(), 'qwen3_4b.gguf-124-1764000000000-ctx4096-chunk64-build3');
      model.setLastModifiedSync(DateTime.fromMillisecondsSinceEpoch(1764000005000));
      expect(key(), 'qwen3_4b.gguf-124-1764000005000-ctx4096-chunk64-build3');
    });

    test('the model key of a missing model file cannot be made', () {
      expect(
        () => PromptReadingStore.modelKeyFor(
            modelPath: '${root.path}/missing.gguf', contextSize: 4096, chunkTokens: 64, buildTag: '3'),
        throwsA(isA<FileSystemException>()),
      );
    });

    test('a model key that is not one path segment is refused', () {
      expect(() => store(modelKey: 'a/b'), throwsArgumentError);
      expect(() => store(modelKey: '..'), throwsArgumentError);
      expect(() => store(modelKey: ''), throwsArgumentError);
    });
  });

  group('saving', () {
    test('a reading is found after it is saved, and not before', () {
      final s = store();
      expect(s.find([1, 2, 3]), isNull);
      saveBytes(s, [1, 2, 3], 10 + PromptReadingStore.sealBytes);
      expect(s.find([1, 2, 3]), s.pathOf([1, 2, 3]));
      expect(File(s.pathOf([1, 2, 3])).lengthSync(), 10 + PromptReadingStore.sealBytes);
      expect(s.find([1, 2, 4]), isNull);
      // Another store over the same root and model key finds it too.
      expect(store().find([1, 2, 3]), s.pathOf([1, 2, 3]));
      expect(store(modelKey: 'model-b').find([1, 2, 3]), isNull);
    });

    test('the reading is written under a temporary name and only then given its own', () {
      final s = store();
      late String writtenTo;
      s.save([1, 2, 3], (path) {
        writtenTo = path;
        File(path).writeAsBytesSync(Uint8List(10));
        // Not visible as a reading while it is being written.
        expect(s.find([1, 2, 3]), isNull);
      });
      expect(writtenTo, isNot(s.pathOf([1, 2, 3])));
      expect(writtenTo, startsWith('${root.path}/model-a/'));
      expect(files(), ['model-a/${PromptReadingStore.tokensHash([1, 2, 3])}.reading']);
    });

    test('a write that fails leaves no file, partial or temporary, and reports the failure', () {
      final s = store();
      expect(
        () => s.save([1, 2, 3], (path) {
          File(path).writeAsBytesSync(Uint8List(4));
          throw StateError('disk full');
        }),
        throwsStateError,
      );
      expect(files(), isEmpty);
      expect(s.find([1, 2, 3]), isNull);
    });

    test('a write that produces no file is a failed save', () {
      final s = store();
      expect(() => s.save([1, 2, 3], (_) {}), throwsA(isA<FileSystemException>()));
      expect(files(), isEmpty);
    });

    test('a temporary file left by a write that was cut short is removed by the next save', () {
      final s = store();
      saveBytes(s, [1], 10);
      final leftover = File('${s.pathOf([9])}.tmp')..writeAsBytesSync(Uint8List(500));
      expect(s.find([9]), isNull);
      saveBytes(s, [2], 10);
      expect(leftover.existsSync(), isFalse);
      expect(files(), hasLength(2));
    });

    test('saving a reading again replaces it', () {
      final s = store();
      saveBytes(s, [1, 2, 3], 10 + PromptReadingStore.sealBytes);
      saveBytes(s, [1, 2, 3], 20 + PromptReadingStore.sealBytes);
      expect(files(), hasLength(1));
      expect(File(s.pathOf([1, 2, 3])).lengthSync(), 20 + PromptReadingStore.sealBytes);
      expect(s.isIntact([1, 2, 3]), isTrue);
    });
  });

  group('the seal of a reading', () {
    /// Bytes that differ from place to place, so a moved or zeroed stretch is noticed.
    Uint8List content(int length) => Uint8List.fromList([for (var i = 0; i < length; i++) (i * 31 + i ~/ 251) & 0xff]);

    File saved(PromptReadingStore s, List<int> tokens, Uint8List bytes) {
      s.save(tokens, (path) => File(path).writeAsBytesSync(bytes));
      return File(s.pathOf(tokens));
    }

    test('a saved reading is intact: what was written, unchanged, followed by the seal', () {
      final s = store(maxBytes: 1 << 22);
      final bytes = content(1000);
      final file = saved(s, [1, 2, 3], bytes);
      expect(s.isIntact([1, 2, 3]), isTrue);
      final onDisk = file.readAsBytesSync();
      expect(onDisk.length, 1000 + PromptReadingStore.sealBytes);
      expect(onDisk.sublist(0, 1000), bytes);
      // Checking does not change the file.
      expect(s.isIntact([1, 2, 3]), isTrue);
      expect(file.readAsBytesSync(), onDisk);
    });

    test('readings of every small length are intact, also an empty one', () {
      final s = store(maxBytes: 1 << 22);
      for (var n = 0; n <= 40; n++) {
        saved(s, [n], content(n));
        expect(s.isIntact([n]), isTrue, reason: 'length $n');
      }
    });

    test('a reading longer than one read buffer, with a length that is no multiple of eight, is intact', () {
      final s = store(maxBytes: 1 << 24);
      final bytes = content((1 << 20) * 2 + 13);
      final file = saved(s, [1], bytes);
      expect(s.isIntact([1]), isTrue);

      // One changed byte anywhere is noticed: in the first buffer, in the second and in the last bytes.
      for (final at in [5, (1 << 20) + 77, bytes.length - 2]) {
        final damaged = Uint8List.fromList(file.readAsBytesSync());
        damaged[at] ^= 0x01;
        File(s.pathOf([2])).writeAsBytesSync(damaged);
        expect(s.isIntact([2]), isFalse, reason: 'byte $at');
      }
    });

    test('a reading cut short is not intact, wherever it was cut', () {
      final s = store(maxBytes: 1 << 22);
      final file = saved(s, [1], content(1000));
      final whole = file.readAsBytesSync();
      for (final length in [whole.length - 1, whole.length - PromptReadingStore.sealBytes, 500, 8, 0]) {
        file.writeAsBytesSync(whole.sublist(0, length));
        expect(s.isIntact([1]), isFalse, reason: 'cut to $length bytes');
      }
      file.writeAsBytesSync(whole);
      expect(s.isIntact([1]), isTrue);
    });

    test('a reading with a changed, zeroed or added byte is not intact', () {
      final s = store(maxBytes: 1 << 22);
      final file = saved(s, [1], content(1000));
      final whole = file.readAsBytesSync();

      for (final at in [0, 499, 999, 1000, 1010, whole.length - 1]) {
        final damaged = Uint8List.fromList(whole);
        damaged[at] ^= 0x80;
        file.writeAsBytesSync(damaged);
        expect(s.isIntact([1]), isFalse, reason: 'byte $at changed');
      }
      // A stretch that was never written reads as zeros (a power cut after the file got its size).
      final zeroed = Uint8List.fromList(whole)..fillRange(256, 512, 0);
      file.writeAsBytesSync(zeroed);
      expect(s.isIntact([1]), isFalse);
      file.writeAsBytesSync(Uint8List(whole.length));
      expect(s.isIntact([1]), isFalse);
      // Bytes after the seal, or between the reading and the seal.
      file.writeAsBytesSync([...whole, 0]);
      expect(s.isIntact([1]), isFalse);
      file.writeAsBytesSync([...whole.sublist(0, 1000), 7, ...whole.sublist(1000)]);
      expect(s.isIntact([1]), isFalse);
    });

    test('two stretches that changed places are noticed', () {
      final s = store(maxBytes: 1 << 22);
      final file = saved(s, [1], content(1024));
      final whole = file.readAsBytesSync();
      final swapped = Uint8List.fromList(whole)
        ..setRange(0, 64, whole, 512)
        ..setRange(512, 576, whole, 0);
      file.writeAsBytesSync(swapped);
      expect(s.isIntact([1]), isFalse);
    });

    test('a file that was put there without a seal is not intact, and neither is a missing one', () {
      final s = store();
      File(s.pathOf([1]))
        ..createSync(recursive: true)
        ..writeAsBytesSync(content(1000));
      expect(s.find([1]), isNotNull);
      expect(s.isIntact([1]), isFalse);
      expect(s.isIntact([2]), isFalse);
    });

    test('the seal is on the file before it gets its name', () {
      final s = store(maxBytes: 1 << 22);
      s.save([1], (path) => File(path).writeAsBytesSync(content(100)));
      // Found means sealed: there is no moment a found reading lacks its seal.
      expect(s.find([1]), isNotNull);
      expect(File(s.pathOf([1])).lengthSync(), 100 + PromptReadingStore.sealBytes);
    });
  });

  group('the size limit', () {
    test('after a save the least recently used readings are deleted until the total is within the limit', () {
      final s = store(maxBytes: 1000);
      saveBytes(s, [1], 400);
      saveBytes(s, [2], 400);
      setUsed(s, [1], const Duration(hours: 2));
      setUsed(s, [2], const Duration(hours: 1));
      // 1200 bytes: the oldest goes, the other two fit.
      saveBytes(s, [3], 400);
      expect(s.find([1]), isNull);
      expect(s.find([2]), isNotNull);
      expect(s.find([3]), isNotNull);

      // 400 + 400 + 700: both older ones must go.
      setUsed(s, [2], const Duration(hours: 2));
      setUsed(s, [3], const Duration(hours: 1));
      saveBytes(s, [4], 700);
      expect(files(), ['model-a/${PromptReadingStore.tokensHash([4])}.reading']);
    });

    test('a total of exactly the limit deletes nothing', () {
      final s = store(maxBytes: 1000);
      saveBytes(s, [1], 500);
      setUsed(s, [1], const Duration(hours: 1));
      saveBytes(s, [2], 500);
      expect(files(), hasLength(2));
    });

    test('the reading just saved is the last to go, whatever the file times say', () {
      final s = store(maxBytes: 1000);
      saveBytes(s, [1], 600);
      // A clock that jumped: the older reading looks newer than the one saved next.
      File(s.pathOf([1])).setLastModifiedSync(DateTime.now().add(const Duration(days: 1)));
      saveBytes(s, [2], 600);
      expect(s.find([1]), isNull);
      expect(s.find([2]), isNotNull);
    });

    test('using a reading makes it the most recently used', () {
      final s = store(maxBytes: 1000);
      saveBytes(s, [1], 400);
      saveBytes(s, [2], 400);
      setUsed(s, [1], const Duration(hours: 2));
      setUsed(s, [2], const Duration(hours: 1));
      final before = DateTime.now().subtract(const Duration(seconds: 2));
      s.touch([1]);
      expect(File(s.pathOf([1])).lastModifiedSync().isAfter(before), isTrue);
      saveBytes(s, [3], 400);
      expect(s.find([1]), isNotNull);
      expect(s.find([2]), isNull);
      expect(s.find([3]), isNotNull);
    });

    test('readings of other model keys are deleted first, as whole directories', () {
      final old = store(modelKey: 'model-old', maxBytes: 100000);
      saveBytes(old, [1], 300);
      saveBytes(old, [2], 300);
      final s = store(maxBytes: 1000);
      saveBytes(s, [1], 300);
      // The readings of this model are the least recently used of all.
      setUsed(s, [1], const Duration(hours: 5));
      expect(files(), hasLength(3));

      // 1300 bytes: the other model's directory goes, this model's old reading stays.
      saveBytes(s, [2], 400);
      expect(Directory('${root.path}/model-old').existsSync(), isFalse);
      expect(s.find([1]), isNotNull);
      expect(s.find([2]), isNotNull);
    });

    test('other model keys are deleted least recently used first, and only as many as needed', () {
      final oldest = store(modelKey: 'model-oldest', maxBytes: 100000);
      final older = store(modelKey: 'model-older', maxBytes: 100000);
      saveBytes(oldest, [1], 300);
      saveBytes(older, [1], 300);
      setUsed(oldest, [1], const Duration(hours: 3));
      setUsed(older, [1], const Duration(hours: 1));
      final s = store(maxBytes: 1000);
      // 300 + 300 + 500 = 1100: deleting the directory used longest ago is enough.
      saveBytes(s, [1], 500);
      expect(Directory('${root.path}/model-oldest').existsSync(), isFalse);
      expect(older.find([1]), isNotNull);
      expect(s.find([1]), isNotNull);
    });

    test('a root given with a trailing slash is the same store, and its own directory is not taken for another', () {
      final s = PromptReadingStore(root: '${root.path}/', modelKey: 'model-a', maxBytes: 1000);
      expect(s.pathOf([1]), store().pathOf([1]));
      saveBytes(s, [1], 400);
      setUsed(s, [1], const Duration(hours: 1));
      saveBytes(store(modelKey: 'model-b', maxBytes: 100000), [1], 400);
      // 1200 bytes: the other model's directory goes, not this model's older reading.
      saveBytes(s, [2], 400);
      expect(s.find([1]), isNotNull);
      expect(s.find([2]), isNotNull);
      expect(Directory('${root.path}/model-b').existsSync(), isFalse);
    });

    test('a file that is no reading counts towards the total and is deleted like one', () {
      final s = store(maxBytes: 1000);
      File('${root.path}/stray.bin').writeAsBytesSync(Uint8List(800));
      saveBytes(s, [1], 400);
      expect(files(), ['model-a/${PromptReadingStore.tokensHash([1])}.reading']);
    });

    test('a reading larger than the limit is not kept, and is not written a second time', () {
      final s = store(maxBytes: 1000);
      saveBytes(s, [1], 1200);
      expect(files(), isEmpty);
      expect(s.find([1]), isNull);
      var writes = 0;
      s.save([1], (path) {
        writes++;
        File(path).writeAsBytesSync(Uint8List(1200));
      });
      expect(writes, 0);
      // A new store (the next model load) tries again.
      store(maxBytes: 5000).save([1], (path) {
        writes++;
        File(path).writeAsBytesSync(Uint8List(1200));
      });
      expect(writes, 1);
      expect(files(), hasLength(1));
    });
  });

  group('deleting', () {
    test('a deleted reading is not found any more; deleting one that is not there does nothing', () {
      final s = store();
      saveBytes(s, [1], 10);
      saveBytes(s, [2], 10);
      s.delete([1]);
      expect(s.find([1]), isNull);
      expect(s.find([2]), isNotNull);
      s.delete([1]);
      s.touch([1]);
      expect(files(), hasLength(1));
    });

    test('deleting everything removes the readings of every model key', () async {
      saveBytes(store(), [1], 10);
      saveBytes(store(modelKey: 'model-b'), [1], 10);
      File('${root.path}/model-a/left.tmp').writeAsBytesSync(Uint8List(5));
      await PromptReadingStore.deleteAll(root.path);
      expect(root.existsSync() ? files() : const <String>[], isEmpty);
      // The store works again afterwards.
      final s = store();
      expect(s.find([1]), isNull);
      saveBytes(s, [1], 10);
      expect(s.find([1]), isNotNull);
    });

    test('deleting everything where nothing was ever kept does nothing', () async {
      await PromptReadingStore.deleteAll('${root.path}/never-made');
      expect(Directory('${root.path}/never-made').existsSync(), isFalse);
    });
  });
}

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/store_release/frames/frame_renderer.dart';
import '../../tool/store_release/frames/frame_rules.dart';
import '../../tool/store_release/frames/labels.dart';
import '../../tool/store_release/frames/png_rgb.dart';
import '../../tool/store_release/frames/store_frames.dart';

/// A frame for the negative tests: valid unless a field is changed.
StoreFrame frame({
  String file = '01_x',
  String scene = 'note',
  List<String> lines = const ['Thoughts in.', 'Notes out.'],
  String key = 'Notes',
  PhonePlacement phone = const PhonePlacement(
    scale: 0.78,
    centerX: 540,
    top: 470,
    tiltDegrees: 0,
  ),
  List<CalloutSpec> callouts = const [],
}) => StoreFrame(
  file: file,
  scene: scene,
  background: FrameBackground.gold,
  headlineLines: lines,
  keyWord: key,
  phone: phone,
  callouts: callouts,
);

/// The set with one frame replaced, for the rules that look at the whole set.
List<StoreFrame> setWith(int index, StoreFrame replacement) => [
  for (var i = 0; i < storeFrames.length; i++)
    i == index ? replacement : storeFrames[i],
];

void main() {
  group('the set', () {
    test('has eight frames with the files, scenes and backgrounds of the '
        'document, and one spare', () {
      expect(storeFrames.map((f) => f.file), [
        '01_thoughts_to_notes',
        '02_one_tap_even_locked',
        '03_sorted_into_folders',
        '04_find_any_thought',
        '05_your_note_your_style',
        '06_every_word_kept',
        '07_you_stay_in_control',
        '08_private_by_design',
      ]);
      expect(storeFrames.map((f) => f.scene), [
        'synthesis_step',
        'lock_screen',
        'folders',
        'search',
        'change_style',
        'note',
        'edit_options',
        'private',
      ]);
      expect(storeFrames.map((f) => f.background), [
        FrameBackground.gold,
        FrameBackground.ink,
        FrameBackground.cream,
        FrameBackground.cream,
        FrameBackground.ink,
        FrameBackground.cream,
        FrameBackground.cream,
        FrameBackground.gold,
      ]);
      expect(spareFrame.file, 'extra/talk_or_type');
      expect(spareFrame.scene, 'thoughts');
      expect(spareFrame.background, FrameBackground.cream);
    });

    test('has the headlines and key words of the document', () {
      String text(StoreFrame f) => f.headlineLines.join(' / ');
      expect(storeFrames.map(text), [
        'Thoughts in. / Notes out.',
        'One tap. / Even locked.',
        'Sorted into / folders.',
        'Find any / thought.',
        'Your note, / your style.',
        'Every word, / kept.',
        'You stay in / control.',
        'Private / by design.',
      ]);
      expect(storeFrames.map((f) => f.keyWord), [
        'Notes',
        'locked',
        'folders',
        'thought',
        'style',
        'kept',
        'control',
        'Private',
      ]);
      expect(text(spareFrame), 'Talk or / type.');
      expect(spareFrame.keyWord, 'type');
    });

    test('keeps every rule of the document', () {
      expect(checkFrameSet(storeFrames, spareFrame), isEmpty);
    });

    test('every headline has two lines, two to four words and the key word '
        'once', () {
      for (final f in [...storeFrames, spareFrame]) {
        expect(f.headlineLines, hasLength(2), reason: f.file);
        final words = headlineWords(f).length;
        expect(words, inInclusiveRange(2, 4), reason: f.file);
        expect(keyWordCount(f), 1, reason: f.file);
        expect(bannedWordsIn(f), isEmpty, reason: f.file);
      }
    });

    test('every frame has an enlarged element, found by labels or by a '
        'rectangle, never both', () {
      for (final f in [...storeFrames, spareFrame]) {
        expect(f.callouts, isNotEmpty, reason: f.file);
        for (final c in f.callouts) {
          expect(
            c.labels.isNotEmpty != (c.rect != null),
            isTrue,
            reason: '${f.file}: exactly one of labels and rect',
          );
          if (c.rect != null) {
            expect(c.rect, hasLength(4), reason: f.file);
            expect(c.rect![0], lessThan(c.rect![2]), reason: f.file);
            expect(c.rect![1], lessThan(c.rect![3]), reason: f.file);
            expect(c.rect![2], lessThanOrEqualTo(1080), reason: f.file);
            expect(c.rect![3], lessThanOrEqualTo(1920), reason: f.file);
          }
        }
      }
    });

    test('every file name is unique and every scene is known', () {
      final files = [...storeFrames, spareFrame].map((f) => f.file).toList();
      expect(files.toSet(), hasLength(files.length));
      for (final f in [...storeFrames, spareFrame]) {
        expect(knownScenes, contains(f.scene));
      }
    });

    test('every phone stays inside its picture on the left and right', () {
      for (final f in [...storeFrames, spareFrame]) {
        expect(
          checkPhoneInside(f, const Size(1080, 1920)),
          isNull,
          reason: f.file,
        );
      }
    });

    test('the thread stays well below the headline and above the bottom', () {
      expect(ThreadWave.centreY - ThreadWave.amplitude, greaterThan(560));
      expect(ThreadWave.centreY + ThreadWave.amplitude, lessThan(1700));
    });
  });

  group('the rules catch', () {
    test('a set that is not eight frames', () {
      expect(
        checkFrameSet(storeFrames.sublist(0, 7), spareFrame).join('\n'),
        contains('8 frames'),
      );
    });

    test('a file name used twice', () {
      final problems = checkFrameSet(
        setWith(1, frame(file: storeFrames[0].file)),
        spareFrame,
      );
      expect(problems.join('\n'), contains('used twice'));
    });

    test('an unknown scene', () {
      final problems = checkFrameSet(
        setWith(1, frame(file: '02_x', scene: 'nowhere')),
        spareFrame,
      );
      expect(problems.join('\n'), contains('unknown scene "nowhere"'));
    });

    test('a headline of one word and of five words', () {
      expect(
        checkFrameSet(
          setWith(0, frame(lines: const ['Notes.', ''], key: 'Notes')),
          spareFrame,
        ).join('\n'),
        contains('has 1 word,'),
      );
      expect(
        checkFrameSet(
          setWith(0, frame(lines: const ['Thoughts in, notes', 'out today.'])),
          spareFrame,
        ).join('\n'),
        contains('has 5 words,'),
      );
    });

    test('a headline that is not two lines', () {
      final problems = checkFrameSet(
        setWith(0, frame(lines: const ['Thoughts in, Notes out.'])),
        spareFrame,
      );
      expect(problems.join('\n'), contains('two lines'));
    });

    test('a key word that is missing or occurs twice', () {
      expect(
        checkFrameSet(setWith(0, frame(key: 'Words')), spareFrame).join('\n'),
        contains('key word "Words" occurs 0 times'),
      );
      expect(
        checkFrameSet(
          setWith(0, frame(lines: const ['Notes in.', 'Notes out.'])),
          spareFrame,
        ).join('\n'),
        contains('key word "Notes" occurs 2 times'),
      );
    });

    test('every forbidden word, in any case, as a whole word only', () {
      for (final word in bannedHeadlineWords) {
        final f = frame(lines: ['Notes ${word.toUpperCase()}.', 'out.']);
        expect(bannedWordsIn(f), [word], reason: word);
      }
      // A word that only contains a forbidden one is fine.
      expect(
        bannedWordsIn(frame(lines: const ['Topics newer.', 'Notes.'])),
        isEmpty,
      );
    });

    test('a callout with both labels and a rectangle, or with neither', () {
      final both = frame(
        callouts: const [
          CalloutSpec(labels: ['A'], rect: [0, 0, 10, 10]),
        ],
      );
      final neither = frame(callouts: const [CalloutSpec()]);
      expect(
        checkFrameSet(setWith(0, both), spareFrame).join('\n'),
        contains('exactly one of labels and rect'),
      );
      expect(
        checkFrameSet(setWith(0, neither), spareFrame).join('\n'),
        contains('exactly one of labels and rect'),
      );
    });

    test('a callout rectangle that is not x1, y1, x2, y2 in the capture', () {
      for (final rect in [
        [0, 0, 10],
        [10, 0, 10, 10],
        [0, 20, 10, 10],
        [0, 0, 1081, 10],
        [-1, 0, 10, 10],
      ]) {
        final bad = frame(callouts: [CalloutSpec(rect: rect)]);
        expect(
          checkFrameSet(setWith(0, bad), spareFrame).join('\n'),
          contains('rect'),
          reason: '$rect',
        );
      }
    });

    test('a phone that leans out through the side of its picture', () {
      final wide = frame(
        phone: const PhonePlacement(
          scale: 0.95,
          centerX: 540,
          top: 470,
          tiltDegrees: 3,
        ),
      );
      expect(
        checkPhoneInside(wide, const Size(1080, 1920)),
        contains('outside'),
      );
    });

    test('a callout that is closer than 24 px to the edge of its picture', () {
      final rect = const Rect.fromLTWH(10, 600, 900, 200);
      expect(checkCalloutInside(rect, 'x'), contains('24'));
      expect(
        checkCalloutInside(const Rect.fromLTWH(24, 600, 1032, 200), 'x'),
        isNull,
      );
      expect(
        checkCalloutInside(const Rect.fromLTWH(24, 600, 1033, 200), 'x'),
        contains('24'),
      );
      expect(
        checkCalloutInside(const Rect.fromLTWH(100, 1700, 300, 197), 'x'),
        contains('24'),
      );
    });
  });

  group('the headline boxes', () {
    test('may cover 20 percent of the picture and no more', () {
      expect(headlineAreaFits([const Size(1000, 400)]), isTrue);
      expect(headlineAreaFits([const Size(1080, 384)]), isTrue);
      expect(headlineAreaFits([const Size(1080, 385)]), isFalse);
    });
  });

  group('phone layout', () {
    test('puts a point of the capture where the tilted phone shows it', () {
      const capture = Size(1080, 1920);
      final straight = PhoneLayout(
        const PhonePlacement(
          scale: 0.78,
          centerX: 540,
          top: 470,
          tiltDegrees: 0,
        ),
        capture,
      );
      // 842.4 px of screen, a bezel of 14 px on each side.
      expect(straight.outerRect.width, closeTo(842.4 + 28, 0.01));
      expect(straight.outerRect.left, closeTo(540 - (842.4 + 28) / 2, 0.01));
      final origin = straight.capturePointToPicture(Offset.zero);
      expect(origin.dx, closeTo(straight.outerRect.left + 14, 0.01));
      expect(origin.dy, closeTo(470 + 14, 0.01));
      final centre = straight.capturePointToPicture(const Offset(540, 960));
      expect(centre.dx, closeTo(540, 0.01));
      expect(centre.dy, closeTo(straight.outerRect.center.dy, 0.01));

      final leaning = PhoneLayout(
        const PhonePlacement(
          scale: 0.78,
          centerX: 540,
          top: 470,
          tiltDegrees: 3,
        ),
        capture,
      );
      // The centre does not move; the top of a clockwise tilt moves right.
      final leanCentre = leaning.capturePointToPicture(const Offset(540, 960));
      expect(leanCentre.dx, closeTo(540, 0.01));
      expect(
        leaning.capturePointToPicture(Offset.zero).dx,
        greaterThan(origin.dx),
      );
    });
  });

  group('side-by-side check picture', () {
    test('is the mean of each block of pixels', () {
      // 4 x 2 pixels, made 2 times smaller: two pixels of 2 x 2 blocks.
      final rgba = Uint8List.fromList([
        0, 0, 0, 255, 100, 100, 100, 255, 10, 20, 30, 255, 10, 20, 30, 255, //
        200,
        200,
        200,
        255,
        100,
        100,
        100,
        255,
        10,
        20,
        30,
        255,
        11,
        21,
        31,
        255,
      ]);
      expect(downscaleRgba(rgba, 4, 2, 2), [
        100, 100, 100, 255, //
        10, 20, 30, 255,
      ]);
      expect(() => downscaleRgba(rgba, 4, 2, 3), throwsArgumentError);
    });

    test('keeps the 1080 x 1920 picture a quarter wide at 270 x 480', () {
      expect(1080 ~/ FrameDesign.overviewWidth, 4);
      expect(1920 % 4, 0);
    });
  });

  group('label matching', () {
    test('takes a whole label, or the first line of it', () {
      expect(labelMatches('Work', 'Work'), isTrue);
      expect(labelMatches('Work\n0 notes', 'Work'), isTrue);
      expect(labelMatches('Work\n0 notes', 'Work\n0 notes'), isTrue);
      expect(labelMatches('Workshop', 'Work'), isFalse);
      expect(labelMatches('0 notes\nWork', 'Work'), isFalse);
    });

    test('takes the beginning with a trailing star', () {
      expect(labelMatches('Clients, 0 notes', 'Clients*'), isTrue);
      expect(labelMatches('Folder Clients', 'Clients*'), isFalse);
    });

    test('takes a part with a leading tilde', () {
      expect(
        labelMatches("Open Mom's birthday now", "~Mom's birthday"),
        isTrue,
      );
      expect(labelMatches('Open', '~Mom'), isFalse);
      // The tilde wins: a trailing star is then a character of the part.
      expect(labelMatches('a b*', '~b*'), isTrue);
      expect(labelMatches('a b', '~b*'), isFalse);
    });
  });

  group('callout rectangle', () {
    const json = '''
[
  {"label": "Work", "bounds": [40, 700, 800, 750]},
  {"label": "Clients\\n0 notes", "bounds": [100, 830, 400, 880]},
  {"label": "Clients", "bounds": [100, 5, 400, 55]},
  {"label": "Projects", "bounds": [100, 950, 500, 1010]}
]
''';
    const capture = Size(1080, 1920);

    test('reads a list of labels with bounds in capture pixels', () {
      final labels = parseLabels(json);
      expect(labels, hasLength(4));
      expect(labels[1].label, 'Clients\n0 notes');
      expect(labels[1].bounds, const Rect.fromLTRB(100, 830, 400, 880));
    });

    test(
      'is the union of the first match of each pattern, plus the margin',
      () {
        final crop = calloutCrop(
          parseLabels(json),
          const ['Work', 'Clients', 'Projects'],
          margin: 20,
          capture: capture,
        );
        // "Clients" matches two labels; the first one counts.
        expect(crop, const Rect.fromLTRB(20, 680, 820, 1030));
      },
    );

    test('stays inside the capture', () {
      final crop = calloutCrop(
        parseLabels(json),
        const ['Work'],
        margin: 100,
        capture: capture,
      );
      expect(crop, const Rect.fromLTRB(0, 600, 900, 850));
      final low = calloutCrop(
        parseLabels('[{"label": "A", "bounds": [1000, 1900, 1070, 1915]}]'),
        const ['A'],
        margin: 50,
        capture: capture,
      );
      expect(low, const Rect.fromLTRB(950, 1850, 1080, 1920));
    });

    test('is the rectangle plus the margin, cut to the capture, when the '
        'element has no label', () {
      const spec = CalloutSpec(rect: [275, 578, 805, 773], margin: 16);
      expect(
        calloutCropOf(spec, capture: capture),
        const Rect.fromLTRB(259, 562, 821, 789),
      );
      expect(
        calloutCropOf(
          const CalloutSpec(rect: [0, 0, 1080, 100], margin: 30),
          capture: capture,
        ),
        const Rect.fromLTRB(0, 0, 1080, 130),
      );
    });

    test('finds a callout by its labels through calloutCropOf too', () {
      final labels = parseLabels(json);
      expect(
        calloutCropOf(
          const CalloutSpec(labels: ['Work', 'Projects'], margin: 20),
          capture: capture,
          labels: labels,
        ),
        calloutCrop(
          labels,
          const ['Work', 'Projects'],
          margin: 20,
          capture: capture,
        ),
      );
      expect(
        () => calloutCropOf(
          const CalloutSpec(labels: ['Work']),
          capture: capture,
        ),
        throwsA(isA<StoreFrameError>()),
      );
    });

    test('is an error when a pattern matches nothing', () {
      expect(
        () => calloutCrop(
          parseLabels(json),
          const ['Work', 'Nowhere'],
          margin: 0,
          capture: capture,
        ),
        throwsA(
          isA<StoreFrameError>().having(
            (e) => e.message,
            'message',
            contains('"Nowhere"'),
          ),
        ),
      );
    });

    test('is an error when the labels are not a list of labels', () {
      expect(
        () => parseLabels('{"label": "x"}'),
        throwsA(isA<StoreFrameError>()),
      );
      expect(
        () => parseLabels('[{"label": "x", "bounds": [1, 2, 3]}]'),
        throwsA(isA<StoreFrameError>()),
      );
    });
  });

  group('PNG writer', () {
    Uint8List sample() {
      // 3 x 2 pixels, RGB.
      return Uint8List.fromList([
        255, 0, 0, 0, 255, 0, 0, 0, 255, //
        10, 20, 30, 40, 50, 60, 70, 80, 90,
      ]);
    }

    /// The chunks of a PNG: type, data, stored CRC.
    List<({String type, Uint8List data, int crc, Uint8List typeAndData})>
    chunks(Uint8List png) {
      final out =
          <({String type, Uint8List data, int crc, Uint8List typeAndData})>[];
      final view = ByteData.sublistView(png);
      var at = 8;
      while (at < png.length) {
        final length = view.getUint32(at);
        final type = String.fromCharCodes(png.sublist(at + 4, at + 8));
        final typeAndData = png.sublist(at + 4, at + 8 + length);
        out.add((
          type: type,
          data: png.sublist(at + 8, at + 8 + length),
          crc: view.getUint32(at + 8 + length),
          typeAndData: typeAndData,
        ));
        at += 12 + length;
      }
      return out;
    }

    test('crc32 is the standard one', () {
      expect(crc32(Uint8List.fromList('123456789'.codeUnits)), 0xCBF43926);
      expect(crc32(Uint8List(0)), 0);
    });

    test('starts with the PNG signature and has IHDR, IDAT, IEND', () {
      final png = encodePngRgb(3, 2, sample());
      expect(png.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10]);
      final all = chunks(png);
      expect(all.first.type, 'IHDR');
      expect(all.last.type, 'IEND');
      expect(all.last.data, isEmpty);
      expect(all.map((c) => c.type), contains('IDAT'));
    });

    test('says 8 bit, colour type 2 (RGB, no alpha), nothing else', () {
      final ihdr = chunks(encodePngRgb(3, 2, sample())).first.data;
      final view = ByteData.sublistView(ihdr);
      expect(view.getUint32(0), 3);
      expect(view.getUint32(4), 2);
      expect(ihdr[8], 8); // bit depth
      expect(ihdr[9], 2); // colour type: truecolour, no alpha
      expect(ihdr[10], 0); // compression
      expect(ihdr[11], 0); // filter method
      expect(ihdr[12], 0); // no interlace
    });

    test('has a correct CRC on every chunk', () {
      for (final c in chunks(encodePngRgb(3, 2, sample()))) {
        expect(crc32(c.typeAndData), c.crc, reason: c.type);
      }
    });

    test('has an IDAT that inflates to height x (1 + width x 3) bytes with '
        'the pixels in it', () {
      final png = encodePngRgb(3, 2, sample());
      final idat = BytesBuilder();
      for (final c in chunks(png).where((c) => c.type == 'IDAT')) {
        idat.add(c.data);
      }
      final raw = Uint8List.fromList(zlib.decode(idat.takeBytes()));
      expect(raw.length, 2 * (1 + 3 * 3));
      expect(raw[0], 0);
      expect(raw.sublist(1, 10), sample().sublist(0, 9));
      expect(raw[10], 0);
      expect(raw.sublist(11, 20), sample().sublist(9, 18));
    });

    test('is read back by its header, and anything else is refused', () {
      final header = readPngHeader(encodePngRgb(3, 2, sample()));
      expect(
        [header.width, header.height, header.bitDepth, header.colorType],
        [3, 2, 8, 2],
      );
      expect(
        () => readPngHeader(Uint8List(40)),
        throwsA(isA<StoreFrameError>()),
      );
      expect(
        () => readPngHeader(Uint8List(5)),
        throwsA(isA<StoreFrameError>()),
      );
    });

    test('rejects pixels of the wrong length', () {
      expect(() => encodePngRgb(3, 2, Uint8List(17)), throwsArgumentError);
    });

    test('takes the pictures of a strip out of its RGBA and refuses a pixel '
        'that is not opaque', () {
      // A strip of 4 x 1 pixels, two pictures of 2 x 1.
      final strip = Uint8List.fromList([
        1, 2, 3, 255, 4, 5, 6, 255, 7, 8, 9, 255, 10, 11, 12, 255, //
      ]);
      expect(cropRgbaToRgb(strip, stripWidth: 4, x: 2, width: 2, height: 1), [
        7,
        8,
        9,
        10,
        11,
        12,
      ]);
      strip[7] = 254;
      expect(
        () => cropRgbaToRgb(strip, stripWidth: 4, x: 0, width: 2, height: 1),
        throwsA(isA<StoreFrameError>()),
      );
    });

    test(
      'splits a large image into several IDAT chunks that still inflate',
      () {
        final big = Uint8List(600 * 400 * 3);
        for (var i = 0; i < big.length; i++) {
          big[i] = (i * 31 + (i >> 8)) & 0xFF;
        }
        final png = encodePngRgb(600, 400, big);
        final idat = BytesBuilder();
        for (final c in chunks(png).where((c) => c.type == 'IDAT')) {
          expect(crc32(c.typeAndData), c.crc);
          idat.add(c.data);
        }
        expect(zlib.decode(idat.takeBytes()).length, 400 * (1 + 600 * 3));
      },
    );
  });
}

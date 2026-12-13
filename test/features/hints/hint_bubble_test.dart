import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/hints/domain/hint.dart';
import 'package:eudaemonia/features/hints/presentation/hint_bubble.dart';
import 'package:eudaemonia/features/hints/presentation/hint_texts.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';
import 'package:eudaemonia/features/theme/app_theme.dart';
import '../../previews/preview_test_harness.dart';

/// The bubble of a one-time hint: pure, its words, an optional field and buttons, and what a tap does.
void main() {
  setUpAll(loadPhoneFonts);

  Future<void> pump(
    WidgetTester tester,
    Widget bubble, {
    Size size = const Size(360, 640),
    double textScale = 1.0,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.darkTheme,
      home: Scaffold(
        body: MediaQuery(
          data: MediaQueryData(size: size, textScaler: TextScaler.linear(textScale)),
          child: ListView(padding: const EdgeInsets.all(16), children: [bubble]),
        ),
      ),
    ));
  }

  group('what it shows', () {
    testWidgets('the words, as one text, in the secondary size', (tester) async {
      await pump(tester, HintBubble(key: const Key('b'), text: hintText(Hint.unreadDot), onDismiss: () {}));
      expect(find.text('A dot marks a note you have not read yet.'), findsOneWidget);
      final text = tester.widget<Text>(find.text('A dot marks a note you have not read yet.'));
      expect(text.textSpan!.style?.fontSize, 12.5);
    });

    testWidgets('a label of the app is drawn stronger than the words around it', (tester) async {
      await pump(tester, HintBubble(text: hintText(Hint.mergeNotes), onDismiss: () {}));
      final root = tester.widget<Text>(find.text('Two notes about the same thing? Edit, then Merge.')).textSpan! as TextSpan;
      final spans = (root.children ?? const <InlineSpan>[]).cast<TextSpan>();
      expect([for (final s in spans) s.text], ['Two notes about the same thing? ', 'Edit', ', then ', 'Merge', '.']);
      expect(spans[1].style?.fontWeight, FontWeight.w700);
      expect(spans[1].style?.color, AppColors.accentAction);
      expect(spans[0].style?.fontWeight, isNot(FontWeight.w700));
    });

    testWidgets('an accent border and the colour of the cards', (tester) async {
      await pump(tester, HintBubble(key: const Key('b'), text: hintText(Hint.unreadDot), onDismiss: () {}));
      final material = tester.widget<Material>(
          find.descendant(of: find.byKey(const Key('b')), matching: find.byType(Material)).first);
      expect(material.color, AppColors.surface);
      final shape = material.shape! as RoundedRectangleBorder;
      expect(shape.side.color.a, greaterThan(0.5));
      expect(shape.side.color.withValues(alpha: 1), AppColors.accentAction);
    });
  });

  group('a tap and the buttons', () {
    testWidgets('a tap on the bubble dismisses it', (tester) async {
      var dismissed = 0;
      await pump(tester, HintBubble(text: hintText(Hint.unreadDot), onDismiss: () => dismissed++));
      await tester.tap(find.text('A dot marks a note you have not read yet.'));
      expect(dismissed, 1);
    });

    testWidgets('a bubble with nothing to dismiss (the Tips screen) does nothing when tapped', (tester) async {
      await pump(tester, HintBubble(text: hintText(Hint.unreadDot)));
      await tester.tap(find.text('A dot marks a note you have not read yet.'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a button acts, then the bubble is dismissed, and the tap does not count twice', (tester) async {
      final log = <String>[];
      await pump(
        tester,
        HintBubble(
          text: hintText(Hint.folderDescription),
          onDismiss: () => log.add('dismissed'),
          buttons: [
            HintButton(key: const Key('edit'), label: editDescriptionLabel, onPressed: (_) => log.add('acted')),
          ],
        ),
      );
      await tester.tap(find.byKey(const Key('edit')));
      expect(log, ['acted', 'dismissed']);
      expect(find.text('Edit description'), findsOneWidget);
    });

    testWidgets('a button without an action only dismisses', (tester) async {
      var dismissed = 0;
      await pump(
        tester,
        HintBubble(
          text: hintText(Hint.workLine),
          onDismiss: () => dismissed++,
          buttons: const [HintButton(key: Key('later'), label: workLineNotNowLabel)],
        ),
      );
      await tester.tap(find.byKey(const Key('later')));
      expect(dismissed, 1);
    });
  });

  group('the field', () {
    HintBubble withField(void Function(String) onSave, VoidCallback onDismiss, [VoidCallback? onNotNow]) => HintBubble(
          text: hintText(Hint.workLine),
          onDismiss: onDismiss,
          field: const HintField(key: Key('field'), hintText: workLineFieldHint, maxLength: maxWorkLineLength),
          buttons: [
            HintButton(key: const Key('save'), label: workLineSaveLabel, onPressed: onSave),
            const HintButton(key: Key('not_now'), label: workLineNotNowLabel),
          ],
        );

    testWidgets('a tap on the field, and typing in it, do not dismiss the bubble', (tester) async {
      var dismissed = 0;
      await pump(tester, withField((_) {}, () => dismissed++));
      await tester.tap(find.byKey(const Key('field')));
      await tester.pump();
      await tester.enterText(find.byKey(const Key('field')), 'I run a bakery');
      await tester.pump();
      expect(dismissed, 0);
      expect(find.text('I run a bakery'), findsOneWidget);
    });

    testWidgets('shows its hint text and keeps a line of at most the longest a work line can be', (tester) async {
      await pump(tester, withField((_) {}, () {}));
      expect(find.text('e.g. I run a small catering business'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('field')), 'x' * 200);
      expect(tester.widget<TextField>(find.byKey(const Key('field'))).controller!.text.length, maxWorkLineLength);
    });

    testWidgets('the button that acts gets what was typed, then the bubble is dismissed', (tester) async {
      final log = <String>[];
      await pump(tester, withField((text) => log.add('saved "$text"'), () => log.add('dismissed')));
      await tester.enterText(find.byKey(const Key('field')), 'I run a bakery');
      await tester.tap(find.byKey(const Key('save')));
      expect(log, ['saved "I run a bakery"', 'dismissed']);
    });

    testWidgets('a button with nothing to do, beside the field, only dismisses', (tester) async {
      final log = <String>[];
      await pump(tester, withField((text) => log.add('saved'), () => log.add('dismissed')));
      await tester.enterText(find.byKey(const Key('field')), 'I run a bakery');
      await tester.tap(find.byKey(const Key('not_now')));
      expect(log, ['dismissed']);
    });

    testWidgets('Save with nothing typed gives an empty text', (tester) async {
      String? got;
      await pump(tester, withField((text) => got = text, () {}));
      await tester.tap(find.byKey(const Key('save')));
      expect(got, '');
    });
  });

  group('it fits a 360 x 640 phone, at the normal text size and at 1.3 times it', () {
    for (final scale in [1.0, 1.3]) {
      testWidgets('every hint, with its buttons, at $scale', (tester) async {
        for (final hint in Hint.values) {
          await pump(
            tester,
            HintBubble(
              key: Key(hint.id),
              text: hintText(hint, thoughtsInNote: 12, noteThreshold: 10, inactivityMinutes: 60),
              onDismiss: () {},
              buttons: switch (hint) {
                Hint.folderDescription => [const HintButton(label: editDescriptionLabel)],
                Hint.workLine => [
                    const HintButton(label: workLineSaveLabel),
                    const HintButton(label: workLineNotNowLabel),
                  ],
                _ => const [],
              },
              field: hint == Hint.workLine
                  ? const HintField(hintText: workLineFieldHint, maxLength: maxWorkLineLength)
                  : null,
            ),
            textScale: scale,
          );
          expect(tester.takeException(), isNull, reason: '${hint.id} at $scale');
          final bubble = tester.getRect(find.byKey(Key(hint.id)));
          expect(bubble.left, greaterThanOrEqualTo(0), reason: hint.id);
          expect(bubble.right, lessThanOrEqualTo(360), reason: hint.id);
        }
      });
    }

    testWidgets('the work line with its field, a full line typed and both buttons, at 1.3', (tester) async {
      await pump(
        tester,
        HintBubble(
          key: const Key('b'),
          text: hintText(Hint.workLine),
          onDismiss: () {},
          field: const HintField(hintText: workLineFieldHint, maxLength: maxWorkLineLength),
          buttons: const [
            HintButton(label: workLineSaveLabel),
            HintButton(label: workLineNotNowLabel),
          ],
        ),
        textScale: 1.3,
      );
      await tester.enterText(find.byType(TextField), 'm' * maxWorkLineLength);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(tester.getRect(find.byKey(const Key('b'))).right, lessThanOrEqualTo(360));
    });

    testWidgets('the edit options, four lines, at 1.3', (tester) async {
      await pump(tester, HintBubble(key: const Key('b'), text: hintText(Hint.editOptions), onDismiss: () {}), textScale: 1.3);
      expect(tester.takeException(), isNull);
      expect(find.textContaining('Join it with another note.'), findsOneWidget);
    });
  });

  group('the lines of the field', () {
    TextField fieldOf(WidgetTester tester) => tester.widget<TextField>(find.byKey(const Key('field')));

    testWidgets('a field has one line unless it is given more: Enter finishes', (tester) async {
      await pump(
        tester,
        const HintBubble(
          text: HintText([HintSpan('A question.')]),
          field: HintField(key: Key('field'), hintText: workLineFieldHint, maxLength: maxWorkLineLength),
        ),
      );
      expect(fieldOf(tester).maxLines, 1);
      expect(fieldOf(tester).minLines, isNull);
      expect(fieldOf(tester).textInputAction, TextInputAction.done);
    });

    testWidgets('a field given more lines grows from one to that many and Enter starts a new line', (tester) async {
      await pump(
        tester,
        const HintBubble(
          text: HintText([HintSpan('A question.')]),
          field: HintField(key: Key('field'), hintText: 'Words', maxLength: 1000, maxLines: 4),
        ),
      );
      expect(fieldOf(tester).minLines, 1);
      expect(fieldOf(tester).maxLines, 4);
      expect(fieldOf(tester).textInputAction, TextInputAction.newline);
      final oneLine = tester.getSize(find.byKey(const Key('field'))).height;
      await tester.enterText(find.byKey(const Key('field')), 'one\ntwo\nthree');
      await tester.pump();
      expect(tester.getSize(find.byKey(const Key('field'))).height, greaterThan(oneLine));
      expect(tester.takeException(), isNull);
    });
  });

  group('the controller of the field', () {
    Widget bubbleWith(TextEditingController? controller, List<String> pressed) => HintBubble(
          text: const HintText([HintSpan('A question.')]),
          field: HintField(key: const Key('field'), hintText: 'Words', maxLength: 1000, maxLines: 4, controller: controller),
          buttons: [HintButton(key: const Key('go'), label: 'Go', onPressed: pressed.add)],
        );

    TextEditingController? fieldController(WidgetTester tester) =>
        tester.widget<TextField>(find.byKey(const Key('field'))).controller;

    testWidgets('one that is given is the one the field uses: it shows what it holds and what is typed goes to it',
        (tester) async {
      final given = TextEditingController(text: 'Typed before.');
      addTearDown(given.dispose);
      final pressed = <String>[];
      await pump(tester, bubbleWith(given, pressed));
      expect(fieldController(tester), same(given));
      expect(find.text('Typed before.'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('field')), 'Typed now.');
      expect(given.text, 'Typed now.');
      await tester.tap(find.byKey(const Key('go')));
      expect(pressed, ['Typed now.']);
    });

    testWidgets('one that is given is not freed with the bubble: its owner keeps the words', (tester) async {
      final given = TextEditingController();
      addTearDown(given.dispose);
      await pump(tester, bubbleWith(given, []));
      await tester.enterText(find.byKey(const Key('field')), 'Kept.');
      await tester.pumpWidget(const SizedBox());
      // A controller that was freed refuses to change.
      given.text = 'Still usable.';
      expect(given.text, 'Still usable.');

      await pump(tester, bubbleWith(given, []));
      expect(find.text('Still usable.'), findsOneWidget);
    });

    testWidgets('without one the bubble has its own, as before, and frees it', (tester) async {
      final pressed = <String>[];
      await pump(tester, bubbleWith(null, pressed));
      final own = fieldController(tester)!;
      await tester.enterText(find.byKey(const Key('field')), 'Own words.');
      expect(own.text, 'Own words.');
      await tester.tap(find.byKey(const Key('go')));
      expect(pressed, ['Own words.']);

      await tester.pumpWidget(const SizedBox());
      expect(() => own.text = 'after', throwsFlutterError);
    });

    testWidgets('without a field the buttons are given nothing typed', (tester) async {
      final pressed = <String>[];
      await pump(tester, HintBubble(
        text: const HintText([HintSpan('A hint.')]),
        buttons: [HintButton(key: const Key('go'), label: 'Go', onPressed: pressed.add)],
      ));
      await tester.tap(find.byKey(const Key('go')));
      expect(pressed, ['']);
    });
  });
}

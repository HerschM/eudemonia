import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/home/application/shell_state.dart';
import 'package:eudaemonia/features/home/presentation/edit_commit_bar.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_cluster.dart';
import 'package:eudaemonia/features/synthesis/presentation/note_markdown_view.dart';
import 'package:eudaemonia/features/synthesis/presentation/notes_view_prefs.dart';

import '../synthesis/notes_view_test_support.dart';
import 'shell_test_harness.dart';

// Round 6, decision 3 (TASK-115): a text is edited where it stands, at its full height; the page
// scrolls; Save / Cancel are one bar of the shell, on the keyboard; no empty band above the keyboard.

/// About 800 words, as the longest thought and note the user edited on the phone.
final String _long = List.generate(800, (i) => 'word$i').join(' ');

const _screen = Size(360, 740);
const _keyboard = 300.0;

Finder get _thoughtField => find.byKey(const Key('inline_edit_textfield'));
Finder get _noteField => find.byKey(const Key('note_edit_field'));
Finder get _bar => find.byType(EditCommitBar);
Finder get _save => find.byKey(const Key('edit_commit_save'));
Finder get _cancel => find.byKey(const Key('edit_commit_cancel'));
Finder get _search => find.byKey(const Key('shell_search_button'));
Finder get _mic => find.byKey(const Key('floating_capture_button'));

Future<void> _useScreen(WidgetTester tester) async {
  tester.view.physicalSize = _screen;
  await tester.pumpAndSettle();
}

Future<void> _raiseKeyboard(WidgetTester tester) async {
  tester.view.viewInsets = const FakeViewPadding(bottom: _keyboard);
  addTearDown(tester.view.resetViewInsets);
  // The keyboard slides up over a few frames, as on a phone.
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pumpAndSettle();
}

/// Every scrollable inside [field] (a text field always has one) has nothing to scroll.
void _expectNoInnerScrolling(WidgetTester tester, Finder field) {
  final inner = find.descendant(of: field, matching: find.byType(Scrollable));
  for (final element in inner.evaluate()) {
    final position = (element as StatefulElement).state as ScrollableState;
    expect(position.position.maxScrollExtent, 0, reason: 'the editor never scrolls inside itself');
  }
  expect(find.descendant(of: field, matching: find.byType(RawScrollbar)), findsNothing);
}

RenderEditable _editable(WidgetTester tester, Finder field) => tester.renderObject<RenderEditable>(
      find.descendant(of: field, matching: find.byWidgetPredicate((w) => w.runtimeType.toString() == '_Editable')),
    );

/// The caret, in screen coordinates.
Rect _caret(WidgetTester tester, Finder field) {
  final editable = _editable(tester, field);
  final local = editable.getLocalRectForCaret(editable.selection!.extent);
  return MatrixUtils.transformRect(editable.getTransformTo(null), local);
}

TextEditingController _controllerOf(WidgetTester tester, Finder field) => tester.widget<TextField>(field).controller!;

void main() {
  setUp(mockShellChannels);
  tearDown(unmockShellChannels);

  group('Capture: an 800-word thought edited in place', () {
    late ShellHarness shell;
    late Note longThought;

    Future<void> pump(WidgetTester tester, {List<Note>? extra}) async {
      final now = DateTime.now();
      longThought = Note(correctedText: _long, isRead: true, createdAt: now.subtract(const Duration(minutes: 1)));
      shell = ShellHarness();
      await shell.pump(tester, notes: [
        Note(correctedText: 'Short one.', isRead: true, createdAt: now),
        longThought,
        ...?extra,
      ]);
      await _useScreen(tester);
    }

    Finder readText() => find.text(_long);

    /// [settle] is off during a recording, whose timer never lets the screen settle.
    Future<void> openNearTop(WidgetTester tester, {bool settle = true}) async {
      final text = tester.getRect(readText());
      await tester.tapAt(text.topLeft + const Offset(40, 10));
      // The bubbles step aside with the Scaffold's own animation.
      if (settle) {
        await tester.pumpAndSettle();
      } else {
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      }
      expect(_thoughtField, findsOneWidget);
    }

    testWidgets('the editor has the text\'s full height and place, scrolls nothing itself, and the caret is where the tap was',
        (tester) async {
      await pump(tester);
      final before = tester.getRect(readText());

      await openNearTop(tester);

      final field = tester.getRect(_thoughtField);
      expect(field.top, closeTo(before.top, 0.5), reason: 'the text stays where it is');
      expect(field.height, closeTo(before.height, 0.5), reason: 'the editor has the height of the text');
      expect(field.height, closeTo(_editable(tester, _thoughtField).size.height, 0.5));
      _expectNoInnerScrolling(tester, _thoughtField);
      final caret = _controllerOf(tester, _thoughtField).selection;
      expect(caret.isCollapsed, isTrue);
      expect(caret.baseOffset, lessThan(60), reason: 'the tap was on the first line, not at the end');
      expect(tester.takeException(), isNull);
    });

    testWidgets('with a 300 px keyboard the bar sits on the keyboard, the caret above it, and no band is left empty',
        (tester) async {
      await pump(tester);
      await openNearTop(tester);
      await _raiseKeyboard(tester);

      expect(tester.takeException(), isNull);
      final keyboardTop = _screen.height - _keyboard;
      final bar = tester.getRect(_bar);
      expect(bar.bottom, closeTo(keyboardTop, 0.5), reason: 'directly above the keyboard');
      expect(bar.left, 0);
      expect(bar.right, _screen.width);
      final list = tester.getRect(find.ancestor(of: _thoughtField, matching: find.byType(ListView)).first);
      expect(list.bottom, closeTo(bar.top, 0.5), reason: 'the list reaches down to the bar: no empty band');
      final caret = _caret(tester, _thoughtField);
      expect(caret.top, greaterThanOrEqualTo(list.top));
      expect(caret.bottom, lessThanOrEqualTo(bar.top), reason: 'the caret line stays above the bar');
      expect(tester.getRect(_save).bottom, lessThanOrEqualTo(keyboardTop));
      expect(_search, findsNothing, reason: 'the bubbles step aside while editing');
      expect(_mic, findsNothing);
    });

    testWidgets('the bar is at the bottom of the screen while the keyboard is down, and the bubbles are hidden',
        (tester) async {
      await pump(tester);
      await openNearTop(tester);
      await tester.pumpAndSettle();

      expect(tester.getRect(_bar).bottom, closeTo(_screen.height, 0.5));
      expect(_search, findsNothing);
      expect(_mic, findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Save commits through the card\'s onEdit; the bar goes and the bubbles come back', (tester) async {
      await pump(tester);
      await openNearTop(tester);
      await _raiseKeyboard(tester);

      await tester.enterText(_thoughtField, 'Shorter now.');
      await tester.tap(_save);
      await tester.pumpAndSettle();

      final stored = (await tester.runAsync(shell.container.read(notesRepositoryProvider).getAllNotes))!;
      expect(stored.firstWhere((n) => n.id == longThought.id).correctedText, 'Shorter now.');
      expect(_thoughtField, findsNothing);
      expect(find.text('Shorter now.'), findsOneWidget);
      expect(_bar, findsNothing);
      expect(shell.container.read(activeInPlaceEditProvider), isNull);

      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(_search, findsOneWidget, reason: 'the bubbles are back');
      expect(tester.takeException(), isNull);
    });

    testWidgets('Cancel restores the text and saves nothing', (tester) async {
      await pump(tester);
      await openNearTop(tester);

      await tester.enterText(_thoughtField, 'Something else.');
      await tester.tap(_cancel);
      await tester.pumpAndSettle();

      expect(_thoughtField, findsNothing);
      expect(readText(), findsOneWidget);
      final stored = (await tester.runAsync(shell.container.read(notesRepositoryProvider).getAllNotes))!;
      expect(stored.firstWhere((n) => n.id == longThought.id).correctedText, _long);
      expect(_bar, findsNothing);
      expect(_search, findsOneWidget);
    });

    testWidgets('during a recording the bubbles stay and the bar sits above them, without overlap', (tester) async {
      await pump(tester);
      await tester.tap(_mic);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      final stop = find.byKey(const Key('floating_capture_button_active'));
      expect(stop, findsOneWidget);

      await openNearTop(tester, settle: false);
      tester.view.viewInsets = const FakeViewPadding(bottom: _keyboard);
      addTearDown(tester.view.resetViewInsets);
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(tester.takeException(), isNull);
      expect(stop, findsOneWidget, reason: 'the stop button stays within reach');
      final bar = tester.getRect(_bar);
      final stopRect = tester.getRect(stop);
      expect(bar.bottom, lessThanOrEqualTo(stopRect.top), reason: 'the bar is above the bubbles');
      expect(stopRect.bottom, lessThanOrEqualTo(_screen.height - _keyboard));
      final caret = _caret(tester, _thoughtField);
      expect(caret.bottom, lessThanOrEqualTo(bar.top));

      await tester.tap(_cancel);
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(_bar, findsNothing);
      await tester.tap(stop);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('while one thought is edited, a tap on another thought\'s text opens nothing', (tester) async {
      await pump(tester);
      await openNearTop(tester);
      final active = shell.container.read(activeInPlaceEditProvider);

      await tester.tap(find.text('Short one.'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(_thoughtField, findsOneWidget);
      expect(_controllerOf(tester, _thoughtField).text, _long, reason: 'the first edit keeps going');
      expect(find.text('Short one.'), findsOneWidget);
      expect(shell.container.read(activeInPlaceEditProvider), same(active));
      expect(tester.takeException(), isNull);
    });

    testWidgets('the active edit is cleared when the edited card goes away', (tester) async {
      await pump(tester);
      await openNearTop(tester);
      expect(shell.container.read(activeInPlaceEditProvider), isNotNull);

      // The screen, and the card with it, goes away; the container stays.
      await tester.pumpWidget(UncontrolledProviderScope(container: shell.container, child: const MaterialApp(home: SizedBox())));
      await tester.pump();

      expect(_thoughtField, findsNothing);
      expect(shell.container.read(activeInPlaceEditProvider), isNull);
    });
  });

  group('Synthesis: an 800-word note edited in place', () {
    late ShellHarness shell;
    final content = '**Long walk**\n\n$_long';

    SynthesisCluster longNote() => SynthesisCluster(
          clusterId: 'long',
          sequenceNumber: '#S-01',
          folder: 'Ideas',
          synthesizedContent: content,
          sessionStart: DateTime(2026, 11, 20, 9),
          sessionEnd: DateTime(2026, 11, 20, 9, 5),
          sessionDuration: const Duration(minutes: 5),
          originNotes: const [],
        );

    Future<void> pump(WidgetTester tester) async {
      shell = ShellHarness();
      await shell.pump(
        tester,
        clusters: [longNote()],
        initialIndex: 1,
        overrides: [notesViewPrefsStoreProvider.overrideWithValue(InMemoryNotesViewPrefsStore(openReadPrefs))],
      );
      await tester.pump();
      await _useScreen(tester);
    }

    Finder readText() => find.byKey(const Key('note_text_tap_long'));

    Future<void> open(WidgetTester tester) async {
      final text = tester.getRect(readText());
      await tester.tapAt(text.topLeft + const Offset(40, 10));
      await tester.pumpAndSettle();
      expect(_noteField, findsOneWidget);
    }

    SynthesisCluster stored() => shell.container.read(synthesisRepositoryProvider).single;

    testWidgets('the editor has the full height of the text, in the read text\'s style and place, and scrolls nothing itself',
        (tester) async {
      await pump(tester);
      final before = tester.getRect(readText());

      await open(tester);

      final field = tester.getRect(_noteField);
      expect(field.top, closeTo(before.top, 0.5), reason: 'the text starts where it was');
      expect(field.left, closeTo(before.left, 0.5));
      expect(field.height, closeTo(_editable(tester, _noteField).size.height, 0.5),
          reason: 'the editor has the height of its text');
      expect(field.height, greaterThan(_screen.height * 3), reason: 'not a box of a few lines');
      _expectNoInnerScrolling(tester, _noteField);
      final field0 = tester.widget<TextField>(_noteField);
      expect(field0.maxLines, isNull);
      expect(field0.style?.fontSize, NoteMarkdownView.defaultStyle.fontSize);
      expect(field0.style?.height, NoteMarkdownView.defaultStyle.height);
      final caret = field0.controller!.selection;
      expect(caret.baseOffset, lessThan(content.length ~/ 20),
          reason: 'the caret goes about where the first line was tapped, not to the end, so the page does not jump');
      expect(tester.takeException(), isNull);
    });

    testWidgets('with a 300 px keyboard the bar sits on the keyboard and the caret above it; the bubbles step aside',
        (tester) async {
      await pump(tester);
      await open(tester);
      await _raiseKeyboard(tester);

      expect(tester.takeException(), isNull);
      final bar = tester.getRect(_bar);
      expect(bar.bottom, closeTo(_screen.height - _keyboard, 0.5));
      final caret = _caret(tester, _noteField);
      expect(caret.top, greaterThanOrEqualTo(0));
      expect(caret.bottom, lessThanOrEqualTo(bar.top), reason: 'the caret line stays above the bar');
      expect(_search, findsNothing);
      expect(_mic, findsNothing);
    });

    testWidgets('Save stores through SessionActions.editNoteText; the bubbles come back', (tester) async {
      await pump(tester);
      await open(tester);
      await tester.enterText(_noteField, '**Mine**\n\nMy own words.');
      await tester.tap(_save);
      await tester.pumpAndSettle();

      expect(_noteField, findsNothing);
      expect(stored().synthesizedContent, '**Mine**\n\nMy own words.');
      expect(stored().isHandEdited, isTrue);
      expect(_bar, findsNothing);
      expect(_search, findsOneWidget);
    });

    testWidgets('an empty text is still refused, with its message, and the editor stays', (tester) async {
      await pump(tester);
      await open(tester);
      await tester.enterText(_noteField, '  ');
      await tester.tap(_save);
      await tester.pumpAndSettle();

      expect(find.text('A note cannot be empty.'), findsOneWidget);
      expect(_noteField, findsOneWidget);
      expect(_bar, findsOneWidget);
      expect(stored().synthesizedContent, content);
    });

    testWidgets('Cancel restores the text and saves nothing', (tester) async {
      await pump(tester);
      await open(tester);
      await tester.enterText(_noteField, 'Something else.');
      await tester.tap(_cancel);
      await tester.pumpAndSettle();

      expect(_noteField, findsNothing);
      expect(stored().synthesizedContent, content);
      expect(stored().isHandEdited, isFalse);
      expect(find.textContaining('word0 word1'), findsOneWidget);
      expect(_search, findsOneWidget);
    });

    testWidgets('the active edit is cleared when the edited note goes away', (tester) async {
      await pump(tester);
      await open(tester);
      expect(shell.container.read(activeInPlaceEditProvider), isNotNull);

      await tester.runAsync(() => shell.container.read(synthesisRepositoryProvider.notifier).deleteCluster('long'));
      await tester.pumpAndSettle();

      expect(_noteField, findsNothing);
      expect(shell.container.read(activeInPlaceEditProvider), isNull);
      expect(_bar, findsNothing);
    });
  });

  group('one edit at a time across the two screens', () {
    testWidgets('while a thought is edited on Capture, a tap on a note\'s text on Synthesis opens nothing', (tester) async {
      final shell = ShellHarness();
      await shell.pump(
        tester,
        notes: [Note(correctedText: 'A thought.', isRead: true, createdAt: DateTime.now())],
        clusters: [shellTestCluster(1)],
        overrides: [notesViewPrefsStoreProvider.overrideWithValue(InMemoryNotesViewPrefsStore(openReadPrefs))],
      );
      await tester.tap(find.text('A thought.'));
      await tester.pumpAndSettle();
      expect(_thoughtField, findsOneWidget);
      final active = shell.container.read(activeInPlaceEditProvider);

      // TASK-160 (the user, 2026-12-13, point 3): the screens are named Thoughts and Notes.
      await tester.tap(find.text('Notes'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('note_text_tap_cluster_1')));
      await tester.pumpAndSettle();

      expect(_noteField, findsNothing);
      expect(shell.container.read(activeInPlaceEditProvider), same(active));
      expect(tester.takeException(), isNull);
    });
  });

  group('EditCommitBar', () {
    testWidgets('Cancel and Save call their callbacks', (tester) async {
      final calls = <String>[];
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: EditCommitBar(onCancel: () => calls.add('cancel'), onSave: () => calls.add('save')),
        ),
      ));
      await tester.tap(_cancel);
      await tester.tap(_save);
      expect(calls, ['cancel', 'save']);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Save'), findsOneWidget);
    });
  });
}

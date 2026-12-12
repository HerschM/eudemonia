import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/home/application/shell_state.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_cluster.dart';
import 'package:eudaemonia/features/synthesis/presentation/notes_view_prefs.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_screen.dart';

import 'notes_view_test_support.dart';

// Round 8, answer r8-04 of the user (2026-12-12): `Open note` of the message about a thought that is part
// of a note opens the note with its text editor open. A request to show a note may now ask for that.

SynthesisCluster _note(String id, int n) => SynthesisCluster(
      clusterId: id,
      sequenceNumber: '#S-0$n',
      folder: 'Work',
      synthesizedContent: '# Note $n\n\nBody of note $n',
      sessionStart: DateTime(2026, 11, 20, 9, 0).add(Duration(hours: n)),
      sessionEnd: DateTime(2026, 11, 20, 9, 5).add(Duration(hours: n)),
      sessionDuration: const Duration(minutes: 5),
      originNotes: const [],
    );

void main() {
  group('the request to show a note', () {
    test('asks for the editor only when told to, and forgets it when cleared', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final request = c.read(synthesisFocusRequestProvider.notifier);
      expect(request.editTextRequested, isFalse);

      request.request('a');
      expect(c.read(synthesisFocusRequestProvider), 'a');
      expect(request.editTextRequested, isFalse);

      request.request('b', editText: true);
      expect(c.read(synthesisFocusRequestProvider), 'b');
      expect(request.editTextRequested, isTrue);

      request.clear();
      expect(c.read(synthesisFocusRequestProvider), isNull);
      expect(request.editTextRequested, isFalse);

      request.request('c');
      expect(request.editTextRequested, isFalse, reason: 'a plain request after one that asked for the editor');
    });
  });

  group('on the Synthesis screen', () {
    late ProviderContainer container;

    Future<void> pump(WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      container = ProviderContainer(overrides: [
        notesViewPrefsStoreProvider.overrideWithValue(InMemoryNotesViewPrefsStore(const NotesViewPrefs(readMode: true, notesOpenByDefault: false))),
        synthesisRepositoryProvider.overrideWith(() => SynthesisRepository([_note('a', 1), _note('b', 2)])),
      ]);
      addTearDown(container.dispose);
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: SynthesisScreen())),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('a request that asks for it opens the note and its text editor', (tester) async {
      await pump(tester);
      expect(find.byKey(const Key('note_edit_field')), findsNothing);

      container.read(synthesisFocusRequestProvider.notifier).request('a', editText: true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));

      expect(container.read(synthesisFocusRequestProvider), isNull, reason: 'consumed');
      expect(container.read(synthesisFocusRequestProvider.notifier).editTextRequested, isFalse);
      final field = find.byKey(const Key('note_edit_field'));
      expect(field, findsOneWidget);
      expect(find.descendant(of: field, matching: find.textContaining('Body of note 1')), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('a request that does not only opens the note: no editor', (tester) async {
      await pump(tester);

      container.read(synthesisFocusRequestProvider.notifier).request('a');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byKey(const Key('note_text_tap_a')), findsOneWidget, reason: 'the note is open');
      expect(find.byKey(const Key('note_edit_field')), findsNothing);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('a note that no longer exists says so and opens no editor', (tester) async {
      await pump(tester);

      container.read(synthesisFocusRequestProvider.notifier).request('gone', editText: true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('That note no longer exists.'), findsOneWidget);
      expect(find.byKey(const Key('note_edit_field')), findsNothing);
      expect(container.read(synthesisFocusRequestProvider.notifier).editTextRequested, isFalse);
      await tester.pump(const Duration(seconds: 5));
    });
  });
}

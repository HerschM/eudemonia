import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/capture/presentation/capture_screen.dart';
import 'package:eudaemonia/features/home/application/shell_state.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_cluster.dart';

import '../home/shell_test_harness.dart';

// Round 6, decision 14: tap-to-edit stays with thoughts not yet in a note; a tap on the text of a
// synthesized thought says, from the bottom, that it is edited in Synthesis, and offers its note.
void main() {
  setUp(mockShellChannels);
  tearDown(unmockShellChannels);

  late ShellHarness shell;

  Future<void> pump(WidgetTester tester) async {
    final thought = Note(
      correctedText: 'Part of a note.',
      state: ThoughtState.synthesized,
      createdAt: DateTime(2026, 11, 20, 9, 1),
    )..id = 41;
    final note = SynthesisCluster(
      clusterId: 'cluster_41',
      sequenceNumber: '#S-01',
      folder: 'Ideas',
      synthesizedContent: '# Walk\n\nPart of a note.',
      sessionStart: DateTime(2026, 11, 20, 9),
      sessionEnd: DateTime(2026, 11, 20, 9, 5),
      sessionDuration: const Duration(minutes: 5),
      originNotes: [SynthesisOriginNote.fromNote(thought)],
    );
    shell = ShellHarness();
    await shell.pump(tester, notes: [thought], clusters: [note]);
    await tester.pumpAndSettle();
  }

  testWidgets('the message floats clear of the bubbles and no editor opens; the tap still reads the thought',
      (tester) async {
    await pump(tester);

    await tester.tap(find.text('Part of a note.'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text(synthesizedThoughtEditNotice), findsOneWidget);
    expect(synthesizedThoughtEditNotice, 'This thought is part of a note. Edit the note in Synthesis.');
    expect(find.text('Open note'), findsOneWidget);
    expect(find.byKey(const Key('inline_edit_textfield')), findsNothing);
    expect(tester.widget<SnackBar>(find.byType(SnackBar)).behavior, SnackBarBehavior.floating);
    final snack = tester.getRect(find.byType(SnackBar));
    final bubbles = tester.getRect(find.byKey(const Key('shell_search_button')));
    expect(snack.bottom, lessThanOrEqualTo(bubbles.top), reason: 'clear of the bottom bubbles');
    final stored = (await tester.runAsync(shell.container.read(notesRepositoryProvider).getAllNotes))!.single;
    expect(stored.isRead, isTrue, reason: 'the tap is still a tap on the card');
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('Open note shows that note in Synthesis', (tester) async {
    await pump(tester);
    TabController tabs() => tester.widget<TabBar>(find.byType(TabBar)).controller!;
    expect(tabs().index, 0);

    await tester.tap(find.text('Part of a note.'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Open note'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(tabs().index, 1, reason: 'the Synthesis tab is shown');
    expect(shell.container.read(synthesisFocusRequestProvider), isNull, reason: 'Synthesis took the request');
    expect(find.byKey(const Key('note_row_cluster_41')), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/core/screen_names.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_texts.dart';

import '../features/home/shell_test_harness.dart';

/// TASK-160 (the user, 2026-12-13, point 3): the two screens the user sees as tabs are named Thoughts
/// and Notes. Only the name shown changes; in code and documents the stages stay Capture and Synthesis.
void main() {
  setUp(mockShellChannels);
  tearDown(unmockShellChannels);

  test('the screens are named Thoughts and Notes', () {
    expect(thoughtsScreenName, 'Thoughts');
    expect(notesScreenName, 'Notes');
  });

  testWidgets('the shell shows the tabs Thoughts and Notes, with their counts, and no tab named Capture or Synthesis',
      (tester) async {
    final shell = ShellHarness();
    await shell.pump(
      tester,
      notes: [for (var i = 0; i < 3; i++) Note(correctedText: 'Thought $i', state: ThoughtState.processed)],
      clusters: [shellTestCluster(1, unread: true), shellTestCluster(2, unread: true)],
    );

    expect(find.descendant(of: find.byType(TabBar), matching: find.text('Thoughts (3)')), findsOneWidget);
    expect(find.descendant(of: find.byType(TabBar), matching: find.text('Notes (2)')), findsOneWidget);
    for (final old in ['Capture', 'Synthesis']) {
      expect(find.descendant(of: find.byType(TabBar), matching: find.textContaining(old)), findsNothing, reason: old);
    }
  });

  testWidgets('without unread items the tabs read exactly Thoughts and Notes', (tester) async {
    final shell = ShellHarness();
    await shell.pump(tester);

    final tabs = find.descendant(of: find.byType(TabBar), matching: find.byType(Text));
    expect([for (final t in tester.widgetList<Text>(tabs)) t.data], ['Thoughts', 'Notes']);
  });

  test('deleting a note says its thoughts stay in Thoughts', () {
    expect(deleteNoteConsequence(1), 'Its 1 thought stays in Thoughts and becomes ready for Synthesis again.');
    expect(deleteNoteConsequence(3), 'Its 3 thoughts stay in Thoughts and become ready for Synthesis again.');
  });
}

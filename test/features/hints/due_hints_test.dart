import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/hints/application/due_hints.dart';
import 'package:eudaemonia/features/hints/domain/dismissed_hints.dart';
import 'package:eudaemonia/features/hints/domain/hint.dart';

/// Which one-time hint is due on Capture and on Synthesis (Round 8, decision 10 of the user). Pure
/// functions of what the screen already knows; the order is the order of [Hint.values].
void main() {
  DismissedHints dismissed([Iterable<Hint> hints = const []]) =>
      DismissedHints(loaded: true, dismissed: {...hints});

  group('the order and what each hint needs', () {
    // Round 8, answers r8-06 and r8-03 (user, 2026-12-12): the tenth hint, `appWasClosed`, is offered on Capture
    // after the first thought.
    test('the hints are in the order they are offered, each on its screen', () {
      expect(Hint.values, [
        Hint.firstThought,
        Hint.appWasClosed,
        Hint.automaticSynthesis,
        Hint.firstNote,
        Hint.editHasMore,
        Hint.editOptions,
        Hint.folderDescription,
        Hint.mergeNotes,
        Hint.unreadDot,
        Hint.workLine,
      ]);
      expect(Hint.firstThought.screen, HintScreen.capture);
      expect(Hint.appWasClosed.screen, HintScreen.capture);
      expect({for (final h in Hint.values.skip(2)) h.screen}, {HintScreen.synthesis});
    });

    test('only editHasMore and workLine wait for another hint, the first note', () {
      expect([for (final h in Hint.values) if (h.after != null) h], [Hint.editHasMore, Hint.workLine]);
      expect(Hint.editHasMore.after, Hint.firstNote);
      expect(Hint.workLine.after, Hint.firstNote);
    });

    test('ids are the stored names and an unknown id is no hint', () {
      expect([for (final h in Hint.values) h.id], [
        'firstThought',
        'appWasClosed',
        'automaticSynthesis',
        'firstNote',
        'editHasMore',
        'editOptions',
        'folderDescription',
        'mergeNotes',
        'unreadDot',
        'workLine',
      ]);
      for (final h in Hint.values) {
        expect(Hint.fromId(h.id), h);
      }
      expect(Hint.fromId('somethingNew'), isNull);
    });
  });

  group('Capture', () {
    test('the first thought is due once Capture holds a thought with its text', () {
      expect(dueCaptureHint(dismissed: dismissed(), thoughtsWithText: 1), Hint.firstThought);
      expect(dueCaptureHint(dismissed: dismissed(), thoughtsWithText: 12), Hint.firstThought);
    });

    test('nothing is due with no thought', () {
      expect(dueCaptureHint(dismissed: dismissed(), thoughtsWithText: 0), isNull);
    });

    test('a dismissed hint is never due again', () {
      expect(dueCaptureHint(dismissed: dismissed([Hint.firstThought]), thoughtsWithText: 5), isNull);
    });

    test('hints of Synthesis dismissed or not make no difference', () {
      expect(dueCaptureHint(dismissed: dismissed([Hint.firstNote, Hint.workLine]), thoughtsWithText: 1),
          Hint.firstThought);
    });

    test('nothing is due before the dismissed hints have been read', () {
      expect(dueCaptureHint(dismissed: const DismissedHints(), thoughtsWithText: 3), isNull);
      expect(dueCaptureHint(dismissed: const DismissedHints(), thoughtsWithText: 3, waitedWithoutApp: 2), isNull);
    });

    // Round 8, answers r8-06 and r8-03 (user, 2026-12-12): after the app was swiped away or closed by Android,
    // thoughts waited for it; the next start says that notes are written only while the app stays in the
    // recent apps.
    group('the app was closed', () {
      test('is due only when this start of the app found thoughts that had waited for it', () {
        expect(dueCaptureHint(dismissed: dismissed([Hint.firstThought]), thoughtsWithText: 1, waitedWithoutApp: 1),
            Hint.appWasClosed);
        expect(dueCaptureHint(dismissed: dismissed([Hint.firstThought]), thoughtsWithText: 4, waitedWithoutApp: 12),
            Hint.appWasClosed);
        expect(dueCaptureHint(dismissed: dismissed([Hint.firstThought]), thoughtsWithText: 4, waitedWithoutApp: 0),
            isNull);
        expect(dueCaptureHint(dismissed: dismissed([Hint.firstThought]), thoughtsWithText: 4), isNull,
            reason: 'by default nothing waited');
      });

      test('is not due once it was dismissed', () {
        expect(
          dueCaptureHint(
              dismissed: dismissed([Hint.firstThought, Hint.appWasClosed]), thoughtsWithText: 4, waitedWithoutApp: 3),
          isNull,
        );
      });

      test('comes after the first thought, which is offered first', () {
        expect(dueCaptureHint(dismissed: dismissed(), thoughtsWithText: 2, waitedWithoutApp: 3), Hint.firstThought);
        expect(dueCaptureHint(dismissed: dismissed([Hint.appWasClosed]), thoughtsWithText: 2, waitedWithoutApp: 3),
            Hint.firstThought);
      });

      test('has a thought with its text to sit under: with none it is not due', () {
        expect(dueCaptureHint(dismissed: dismissed([Hint.firstThought]), thoughtsWithText: 0, waitedWithoutApp: 3),
            isNull);
      });

      test('one hint per visit: nothing more once one was dismissed, the next waits for the screen to be shown again', () {
        expect(
          dueCaptureHint(
              dismissed: dismissed([Hint.firstThought]),
              thoughtsWithText: 2,
              waitedWithoutApp: 3,
              hintDismissedThisVisit: true),
          isNull,
        );
        expect(
          dueCaptureHint(
              dismissed: dismissed([Hint.firstThought]),
              thoughtsWithText: 2,
              waitedWithoutApp: 3,
              hintDismissedThisVisit: false),
          Hint.appWasClosed,
        );
      });

      test('hints of Synthesis dismissed or not make no difference', () {
        expect(dueCaptureHint(dismissed: dismissed([Hint.firstThought, Hint.workLine]), thoughtsWithText: 1, waitedWithoutApp: 1),
            Hint.appWasClosed);
      });

      test('is never due on Synthesis, and does not count as a hint of Synthesis left', () {
        expect(dueSynthesisHint(const SynthesisHintFacts(noteCount: 3, firstListedId: 'a'), dismissed([Hint.firstNote]))?.hint,
            isNot(Hint.appWasClosed));
        final allButTheClosedApp = Hint.values.where((h) => h.screen == HintScreen.synthesis).toList();
        expect(synthesisHintsLeft(dismissed(allButTheClosedApp)), isFalse);
      });
    });
  });

  group('Synthesis, each hint on its own', () {
    DueHint? due(SynthesisHintFacts facts, [Iterable<Hint> done = const []]) =>
        dueSynthesisHint(facts, dismissed(done));

    test('nothing is due with no data', () {
      expect(due(const SynthesisHintFacts()), isNull);
      expect(due(const SynthesisHintFacts(hasWritingModel: true)), isNull);
    });

    test('automaticSynthesis: thoughts wait, no note exists yet and a writing model is chosen', () {
      final d = due(const SynthesisHintFacts(pendingThoughts: 2, hasWritingModel: true))!;
      expect(d.hint, Hint.automaticSynthesis);
      expect(d.noteId, isNull);
    });

    test('automaticSynthesis is not due when no thought waits, or once a note exists', () {
      expect(due(const SynthesisHintFacts(pendingThoughts: 0, hasWritingModel: true)), isNull);
      final withNote = due(const SynthesisHintFacts(
          pendingThoughts: 2, noteCount: 1, firstListedId: 'a', hasWritingModel: true))!;
      expect(withNote.hint, isNot(Hint.automaticSynthesis));
    });

    test('automaticSynthesis is not due while no writing model is chosen: nothing would write the notes', () {
      expect(due(const SynthesisHintFacts(pendingThoughts: 2)), isNull);
      expect(due(const SynthesisHintFacts(pendingThoughts: 2, hasWritingModel: false)), isNull);
    });

    test('firstNote: the first note exists, and it sits under the newest listed note', () {
      final d = due(const SynthesisHintFacts(noteCount: 1, firstListedId: 'a'))!;
      expect(d.hint, Hint.firstNote);
      expect(d.noteId, 'a');
    });

    test('firstNote is due, with no place, when the filter lists no note', () {
      final d = due(const SynthesisHintFacts(noteCount: 3))!;
      expect(d.hint, Hint.firstNote);
      expect(d.noteId, isNull);
    });

    test('editHasMore: after firstNote was dismissed, in Read mode', () {
      final d = due(const SynthesisHintFacts(noteCount: 1, firstListedId: 'a'), [Hint.firstNote])!;
      expect(d.hint, Hint.editHasMore);
      expect(d.noteId, isNull);
    });

    test('editHasMore is not due when firstNote was not dismissed, or no note is left', () {
      expect(due(const SynthesisHintFacts(noteCount: 1, firstListedId: 'a'))!.hint, Hint.firstNote);
      expect(due(const SynthesisHintFacts(), [Hint.firstNote]), isNull);
    });

    test('editHasMore is not due while the user is in Edit mode: they found it', () {
      const facts = SynthesisHintFacts(noteCount: 1, firstListedId: 'a', editMode: true);
      final d = due(facts, [Hint.firstNote]);
      expect(d?.hint, isNot(Hint.editHasMore));
      expect(d?.hint, Hint.workLine, reason: 'nothing open, so the next one due is the line about work');
    });

    test('editOptions: Edit mode with a note open, under the first open note', () {
      final d = due(
        const SynthesisHintFacts(noteCount: 2, firstListedId: 'a', editMode: true, firstOpenListedId: 'b'),
        [Hint.firstNote, Hint.editHasMore],
      )!;
      expect(d.hint, Hint.editOptions);
      expect(d.noteId, 'b');
    });

    test('editOptions is not due in Read mode, or in Edit mode with no note open', () {
      final both = [Hint.firstNote, Hint.editHasMore, Hint.mergeNotes, Hint.workLine];
      expect(
        due(const SynthesisHintFacts(noteCount: 2, firstListedId: 'a', firstOpenListedId: 'b'), both),
        isNull,
      );
      expect(due(const SynthesisHintFacts(noteCount: 2, firstListedId: 'a', editMode: true), both), isNull);
    });

    test('folderDescription: a note was just moved to another folder, under that note', () {
      final d = due(
        const SynthesisHintFacts(noteCount: 1, firstListedId: 'a', moved: MovedNote(noteId: 'a', folder: 'Work')),
        [Hint.firstNote, Hint.editHasMore],
      )!;
      expect(d.hint, Hint.folderDescription);
      expect(d.noteId, 'a');
    });

    test('folderDescription is due after every move until it was dismissed once', () {
      const first = SynthesisHintFacts(noteCount: 2, moved: MovedNote(noteId: 'a', folder: 'Work'));
      const second = SynthesisHintFacts(noteCount: 2, moved: MovedNote(noteId: 'b', folder: 'Journal'));
      final before = [Hint.firstNote, Hint.editHasMore, Hint.mergeNotes, Hint.workLine];
      expect(due(first, before)!.noteId, 'a');
      expect(due(second, before)!.noteId, 'b');
      expect(due(first, [...before, Hint.folderDescription]), isNull);
      expect(due(second, [...before, Hint.folderDescription]), isNull);
    });

    test('folderDescription is not due for a folder whose description cannot be edited', () {
      final d = due(
        const SynthesisHintFacts(noteCount: 1, moved: MovedNote(noteId: 'a', folder: 'Uncategorized')),
        [Hint.firstNote, Hint.editHasMore, Hint.workLine],
      );
      expect(d, isNull);
    });

    test('folderDescription comes ahead of every other hint, due or not dismissed', () {
      const facts = SynthesisHintFacts(
        pendingThoughts: 2,
        noteCount: 3,
        hasWritingModel: true,
        firstListedId: 'a',
        firstUnreadListedId: 'a',
        editMode: true,
        firstOpenListedId: 'a',
        moved: MovedNote(noteId: 'a', folder: 'Personal'),
      );
      expect(due(facts)!.hint, Hint.folderDescription, reason: 'ahead of firstNote');
      expect(due(facts, [Hint.firstNote, Hint.editHasMore])!.hint, Hint.folderDescription, reason: 'ahead of editOptions');
    });

    test('mergeNotes: two or more notes exist, under the control, not under a note', () {
      final done = [Hint.firstNote, Hint.editHasMore];
      final d = due(const SynthesisHintFacts(noteCount: 2, firstListedId: 'a'), done)!;
      expect(d.hint, Hint.mergeNotes);
      expect(d.noteId, isNull);
      expect(due(const SynthesisHintFacts(noteCount: 1, firstListedId: 'a'), [...done, Hint.workLine]), isNull);
    });

    test('unreadDot: a note not read yet is listed, under the first of them', () {
      final done = [Hint.firstNote, Hint.editHasMore];
      final d = due(const SynthesisHintFacts(noteCount: 1, firstListedId: 'a', firstUnreadListedId: 'a'), done)!;
      expect(d.hint, Hint.unreadDot);
      expect(d.noteId, 'a');
      final other = due(const SynthesisHintFacts(noteCount: 3, firstListedId: 'a', firstUnreadListedId: 'c'),
          [...done, Hint.mergeNotes])!;
      expect(other.noteId, 'c');
    });

    test('workLine: after firstNote was dismissed, with nothing else due, above the list', () {
      final d = due(const SynthesisHintFacts(noteCount: 1, firstListedId: 'a'), [Hint.firstNote, Hint.editHasMore])!;
      expect(d.hint, Hint.workLine);
      expect(d.noteId, isNull);
    });
  });

  group('Synthesis, one hint a visit', () {
    const facts = SynthesisHintFacts(noteCount: 3, firstListedId: 'a', hintDismissedThisVisit: true);

    test('after a hint was dismissed on the screen no other is due, until the screen is shown again', () {
      expect(dueSynthesisHint(facts, dismissed([Hint.firstNote])), isNull);
      expect(dueSynthesisHint(facts, dismissed()), isNull, reason: 'not even the first one');
      expect(dueSynthesisHint(const SynthesisHintFacts(noteCount: 3, firstListedId: 'a'), dismissed([Hint.firstNote]))!.hint,
          Hint.editHasMore, reason: 'the visit that follows');
    });

    test('a move is the exception: its hint is due at once, whatever was dismissed this visit', () {
      final d = dueSynthesisHint(
        const SynthesisHintFacts(
            noteCount: 3, firstListedId: 'a', hintDismissedThisVisit: true, moved: MovedNote(noteId: 'b', folder: 'Journal')),
        dismissed([Hint.firstNote]),
      )!;
      expect(d.hint, Hint.folderDescription);
      expect(d.noteId, 'b');
    });

    test('and once it was dismissed for good, a move brings nothing, this visit or another', () {
      for (final visit in [true, false]) {
        final d = dueSynthesisHint(
          SynthesisHintFacts(
              noteCount: 3, firstListedId: 'a', hintDismissedThisVisit: visit, moved: const MovedNote(noteId: 'b', folder: 'Journal')),
          dismissed([Hint.firstNote, Hint.editHasMore, Hint.mergeNotes, Hint.workLine, Hint.folderDescription]),
        );
        expect(d, isNull, reason: 'visit $visit');
      }
    });
  });

  group('whether a hint of Synthesis is left', () {
    final synthesis = [for (final h in Hint.values) if (h.screen == HintScreen.synthesis) h];

    test('is, until they are all dismissed, and not before they have been read', () {
      expect(synthesisHintsLeft(dismissed()), isTrue);
      expect(synthesisHintsLeft(dismissed([Hint.firstThought])), isTrue);
      for (final left in synthesis) {
        expect(synthesisHintsLeft(dismissed([...Hint.values]..remove(left))), isTrue, reason: left.id);
      }
      expect(synthesisHintsLeft(dismissed(synthesis)), isFalse);
      expect(synthesisHintsLeft(dismissed(Hint.values)), isFalse);
      expect(synthesisHintsLeft(const DismissedHints()), isFalse);
    });
  });

  group('Synthesis, one at a time in the order of the table', () {
    // Everything due at once but a move: waiting thoughts are not (a note exists), the rest is.
    const everything = SynthesisHintFacts(
      pendingThoughts: 2,
      noteCount: 3,
      hasWritingModel: true,
      firstListedId: 'a',
      firstUnreadListedId: 'a',
      firstOpenListedId: 'a',
    );

    test('dismissing one after the other, in Read mode, walks the table, each hint shown once', () {
      final done = <Hint>[];
      final shown = <Hint>[];
      for (var i = 0; i < Hint.values.length; i++) {
        final d = dueSynthesisHint(everything, dismissed(done));
        if (d == null) break;
        expect(done, isNot(contains(d.hint)));
        shown.add(d.hint);
        done.add(d.hint);
      }
      expect(shown, [Hint.firstNote, Hint.editHasMore, Hint.mergeNotes, Hint.unreadDot, Hint.workLine]);
      expect(dueSynthesisHint(everything, dismissed(done)), isNull);
    });

    test('in Edit mode with a note open the options take the place of Edit has more', () {
      const edit = SynthesisHintFacts(
        noteCount: 3,
        firstListedId: 'a',
        firstUnreadListedId: 'a',
        editMode: true,
        firstOpenListedId: 'a',
      );
      final done = <Hint>[];
      final shown = <Hint>[];
      for (var i = 0; i < Hint.values.length; i++) {
        final d = dueSynthesisHint(edit, dismissed(done));
        if (d == null) break;
        shown.add(d.hint);
        done.add(d.hint);
      }
      expect(shown, [Hint.firstNote, Hint.editOptions, Hint.mergeNotes, Hint.unreadDot, Hint.workLine]);
    });

    test('automaticSynthesis comes first on a fresh install, then firstNote once a note is written', () {
      const fresh = SynthesisHintFacts(pendingThoughts: 3, hasWritingModel: true);
      expect(dueSynthesisHint(fresh, dismissed())!.hint, Hint.automaticSynthesis);
      expect(dueSynthesisHint(fresh, dismissed([Hint.automaticSynthesis])), isNull,
          reason: 'no hint is due while only waiting thoughts exist');
      const written = SynthesisHintFacts(noteCount: 1, firstListedId: 'n', firstUnreadListedId: 'n', hasWritingModel: true);
      expect(dueSynthesisHint(written, dismissed([Hint.automaticSynthesis]))!.hint, Hint.firstNote);
    });

    test('a hint whose moment has not come is skipped, the next due one is shown', () {
      const facts = SynthesisHintFacts(noteCount: 2, firstListedId: 'a');
      final done = [Hint.firstNote, Hint.editHasMore];
      expect(dueSynthesisHint(facts, dismissed(done))!.hint, Hint.mergeNotes);
    });

    test('a hint that was dismissed is never due again whatever the screen holds', () {
      for (final hint in Hint.values) {
        final d = dueSynthesisHint(everything, dismissed([hint, Hint.firstNote]));
        expect(d?.hint, isNot(hint));
      }
    });

    test('hints of Capture are never due on Synthesis', () {
      for (var n = 0; n < 4; n++) {
        final d = dueSynthesisHint(SynthesisHintFacts(pendingThoughts: n, noteCount: n, hasWritingModel: true), dismissed());
        expect(d?.hint, isNot(Hint.firstThought));
      }
    });

    test('nothing is due before the dismissed hints have been read', () {
      expect(dueSynthesisHint(everything, const DismissedHints()), isNull);
      expect(
        dueSynthesisHint(
          const SynthesisHintFacts(moved: MovedNote(noteId: 'a', folder: 'Personal')),
          const DismissedHints(),
        ),
        isNull,
      );
    });

    test('the same screen asked again is asked the same, a hint due and not dismissed stays due', () {
      expect(dueSynthesisHint(everything, dismissed())!.hint, Hint.firstNote);
      expect(dueSynthesisHint(everything, dismissed())!.hint, Hint.firstNote);
    });
  });
}

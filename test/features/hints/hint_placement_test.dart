import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/hints/application/due_hints.dart';
import 'package:eudaemonia/features/hints/application/hint_placement.dart';
import 'package:eudaemonia/features/hints/domain/hint.dart';

/// Where the bubble of a hint of Synthesis sits (Round 8, decision 10) and where the tour (TASK-157) puts a
/// tip: one explicit place, with the note it sits at.
void main() {
  group('an ordinary hint due on Synthesis', () {
    test('sits where it always did: above the notes, under the banner, under a note, under a note\'s actions', () {
      expect(placementOfDueHint(const DueHint(Hint.editHasMore)), const HintPlacement(HintPlace.top));
      expect(placementOfDueHint(const DueHint(Hint.mergeNotes)), const HintPlacement(HintPlace.top));
      expect(placementOfDueHint(const DueHint(Hint.workLine)), const HintPlacement(HintPlace.top));
      expect(placementOfDueHint(const DueHint(Hint.automaticSynthesis)), const HintPlacement(HintPlace.underBanner));
      expect(placementOfDueHint(const DueHint(Hint.firstNote, 'a')), const HintPlacement(HintPlace.underNote, 'a'));
      expect(placementOfDueHint(const DueHint(Hint.folderDescription, 'b')), const HintPlacement(HintPlace.underNote, 'b'));
      expect(placementOfDueHint(const DueHint(Hint.unreadDot, 'c')), const HintPlacement(HintPlace.underNote, 'c'));
      expect(placementOfDueHint(const DueHint(Hint.editOptions, 'd')), const HintPlacement(HintPlace.underActions, 'd'));
    });

    test('a hint of Capture has no place on Synthesis', () {
      expect(placementOfDueHint(const DueHint(Hint.firstThought)), isNull);
      expect(placementOfDueHint(const DueHint(Hint.appWasClosed)), isNull);
    });
  });

  group('the tip of the tour on Synthesis', () {
    HintPlacement? place(Hint tip, {String? first, bool edit = false, bool open = false}) =>
        tourPlacement(tip, firstListedId: first, editMode: edit, firstListedOpen: open);

    test('about automatic synthesis sits under the banner place, whatever is listed', () {
      expect(place(Hint.automaticSynthesis), const HintPlacement(HintPlace.underBanner));
      expect(place(Hint.automaticSynthesis, first: 'n1', edit: true, open: true), const HintPlacement(HintPlace.underBanner));
    });

    test('about Edit, merging and the line about work sit at the top, whatever is listed', () {
      for (final tip in [Hint.editHasMore, Hint.mergeNotes, Hint.workLine]) {
        expect(place(tip), const HintPlacement(HintPlace.top), reason: tip.id);
        expect(place(tip, first: 'n1', edit: true, open: true), const HintPlacement(HintPlace.top), reason: tip.id);
      }
    });

    test('about the first note, the folder description and the unread dot sit under the first listed note', () {
      for (final tip in [Hint.firstNote, Hint.folderDescription, Hint.unreadDot]) {
        expect(place(tip, first: 'n1'), const HintPlacement(HintPlace.underNote, 'n1'), reason: tip.id);
        // Edit mode and an open note change nothing for them.
        expect(place(tip, first: 'n1', edit: true, open: true), const HintPlacement(HintPlace.underNote, 'n1'),
            reason: tip.id);
      }
    });

    test('about the options of Edit sits under the actions of the first listed note when it is open in Edit mode', () {
      expect(place(Hint.editOptions, first: 'n1', edit: true, open: true), const HintPlacement(HintPlace.underActions, 'n1'));
    });

    test('about the options of Edit sits under the first listed note when Edit is not on or the note is closed', () {
      expect(place(Hint.editOptions, first: 'n1', edit: false, open: true), const HintPlacement(HintPlace.underNote, 'n1'));
      expect(place(Hint.editOptions, first: 'n1', edit: true, open: false), const HintPlacement(HintPlace.underNote, 'n1'));
      expect(place(Hint.editOptions, first: 'n1'), const HintPlacement(HintPlace.underNote, 'n1'));
    });

    test('with no note listed every tip that sits at a note falls back to the top', () {
      for (final tip in [Hint.firstNote, Hint.folderDescription, Hint.unreadDot, Hint.editOptions]) {
        expect(place(tip), const HintPlacement(HintPlace.top), reason: tip.id);
        // An open note and Edit mode with no note listed change nothing.
        expect(place(tip, edit: true, open: true), const HintPlacement(HintPlace.top), reason: tip.id);
      }
    });

    test('a tip of Capture has no place on Synthesis', () {
      expect(place(Hint.firstThought, first: 'n1'), isNull);
      expect(place(Hint.appWasClosed, first: 'n1'), isNull);
    });

    test('every tip of Synthesis has a place', () {
      for (final tip in Hint.values.where((h) => h.screen == HintScreen.synthesis)) {
        expect(place(tip), isNotNull, reason: tip.id);
      }
    });
  });

  test('a placement is equal to another with the same place and note', () {
    expect(const HintPlacement(HintPlace.underNote, 'a'), const HintPlacement(HintPlace.underNote, 'a'));
    expect(const HintPlacement(HintPlace.underNote, 'a').hashCode, const HintPlacement(HintPlace.underNote, 'a').hashCode);
    expect(const HintPlacement(HintPlace.underNote, 'a'), isNot(const HintPlacement(HintPlace.underNote, 'b')));
    expect(const HintPlacement(HintPlace.top), isNot(const HintPlacement(HintPlace.underBanner)));
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/notices/domain/app_notice.dart';
import 'package:eudaemonia/features/notices/presentation/notice_texts.dart';

// Round 8, decision 5 (the user's review of 2026-12-12): one common place for the app's messages.
// Every text of the list, singular and plural.
void main() {
  final time = DateTime(2026, 12, 12, 10);

  AppNotice rewrite(RewriteFailureKind kind) => AppNotice.rewriteFailed(
        clusterId: 'c1',
        label: '#S-01',
        styleId: 'journal',
        styleLabel: 'Journal entry',
        rewrite: kind,
        time: time,
      );

  group('the texts', () {
    test('thoughts that could not be written, singular and plural', () {
      expect(describeNotice(AppNotice.failedThoughts({1})), '1 thought could not be written into a note.');
      expect(describeNotice(AppNotice.failedThoughts({1, 2})), '2 thoughts could not be written into notes.');
      expect(describeNotice(AppNotice.failedThoughts({for (var i = 0; i < 12; i++) i})),
          '12 thoughts could not be written into notes.');
    });

    test('recordings that could not be transcribed, singular and plural', () {
      expect(describeNotice(AppNotice.failedRecordings(1)), '1 recording could not be transcribed.');
      expect(describeNotice(AppNotice.failedRecordings(3)), '3 recordings could not be transcribed.');
    });

    test('a rewrite that failed names the note, and the style when the user chose one', () {
      // TASK-163 (the user, 2026-12-14): a note's label reads #N-NN and the older words are gone.
      expect(describeNotice(rewrite(RewriteFailureKind.styleChange)),
          '#N-01 could not be rewritten as Journal entry. It is unchanged.');
      expect(describeNotice(rewrite(RewriteFailureKind.again)), '#N-01 could not be written again. It is unchanged.');
    });

    test('the too-long case keeps its own sentence with the note in front', () {
      expect(describeNotice(rewrite(RewriteFailureKind.tooLong)),
          '#N-01: This note is too long for a short summary. It is unchanged.');
    });

    test('a run that failed', () {
      expect(describeNotice(AppNotice.runFailed(time: time)),
          'Synthesis stopped before it finished. What was waiting is still waiting.');
    });

    test('notes not read yet, singular and plural', () {
      expect(describeNotice(AppNotice.unreadNotes(1)), '1 note you have not read yet.');
      expect(describeNotice(AppNotice.unreadNotes(7)), '7 notes you have not read yet.');
    });
  });

  group('the actions', () {
    test('thoughts, recordings and unread notes are viewed; a failed rewrite or run is tried again', () {
      expect(noticeActionLabel(AppNotice.failedThoughts({1})), 'View');
      expect(noticeActionLabel(AppNotice.failedRecordings(1)), 'View');
      expect(noticeActionLabel(AppNotice.unreadNotes(2)), 'View');
      expect(noticeActionLabel(rewrite(RewriteFailureKind.styleChange)), 'Try again');
      expect(noticeActionLabel(rewrite(RewriteFailureKind.again)), 'Try again');
      expect(noticeActionLabel(AppNotice.runFailed(time: time)), 'Try again');
    });

    test('a note too long for a short summary has no action: trying again fails the same way', () {
      expect(noticeActionLabel(rewrite(RewriteFailureKind.tooLong)), isNull);
    });
  });

  test('the section is called Messages', () => expect(noticesSectionTitle, 'Messages'));

  test('the chip tells a screen reader how many messages wait', () {
    expect(describeChipMessages(1), ', 1 message');
    expect(describeChipMessages(4), ', 4 messages');
    expect(describeChipUnread(1), ', 1 unread note');
    expect(describeChipUnread(3), ', 3 unread notes');
  });
}

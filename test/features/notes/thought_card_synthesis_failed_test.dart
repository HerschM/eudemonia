import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/home/presentation/edit_commit_frame.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/presentation/thought_card.dart';
import 'package:eudaemonia/features/synthesis/application/thought_synthesis_state.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';

// Round 8, decision 4 (the user's review of 2026-12-12: "show this thought from the first failure itself
// of synthesis in the failure folder on capture screen"; "Thoughts that couldn't be synthesised should be
// marked as failed after a synthesis failure"): the card of a thought Synthesis could not write is drawn
// as a failed thought, says what happened in one line and offers `Try again`.
const _reply = "Could not be written into a note: the model's answer was not usable.";
const _stopped = 'Could not be written into a note: Synthesis stopped three times before it was done.';

Note _thought(
  String text, {
  String? reason,
  ThoughtState state = ThoughtState.processed,
  String? audio = '/a.wav',
  int id = 7,
  bool written = false,
}) =>
    Note(
      originalAudioPath: audio,
      rawText: text,
      correctedText: text,
      createdAt: DateTime(2026, 12, 12, 9, 30),
      state: state,
      failureReason: reason,
      isRead: true,
      isWritten: written,
    )..id = id;

void main() {
  Future<void> pumpCard(
    WidgetTester tester,
    Note note, {
    VoidCallback? onRetrySynthesis,
    VoidCallback? onRetry,
    ValueChanged<String>? onEdit,
    ValueChanged<String>? onCopy,
    VoidCallback? onDelete,
    VoidCallback? onPlay,
    double textScale = 1.0,
    Size size = const Size(360, 800),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: EditCommitFrame(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: ThoughtCard(
                note: note,
                sequenceNumber: 3,
                onRetrySynthesis: onRetrySynthesis,
                onRetry: onRetry,
                onEdit: onEdit,
                onCopy: onCopy,
                onDelete: onDelete,
                onPlayAudio: onPlay,
              ),
            ),
          ),
        ),
      ),
    ));
  }

  Color chipTextColor(WidgetTester tester, String word) => tester.widget<Text>(find.textContaining(word)).style!.color!;

  Color chipFill(WidgetTester tester, String word) {
    final chip = find.ancestor(of: find.textContaining(word), matching: find.byType(Container)).first;
    return (tester.widget<Container>(chip).decoration! as BoxDecoration).color!;
  }

  group('a thought Synthesis could not write', () {
    testWidgets('keeps the card colour, shows its text, and wears the failed chip in the failed colours', (tester) async {
      await pumpCard(tester, _thought('Renew the passport.', reason: synthesisFailureReply), onRetrySynthesis: () {});

      final card = tester.widget<Container>(find.byType(Container).first).decoration! as BoxDecoration;
      expect(card.color, AppColors.surface, reason: 'Round 6, decision 5: one card colour for every state');
      expect(find.text('Renew the passport.'), findsOneWidget);
      expect(find.text('⚠️ Failed'), findsOneWidget);
      expect(chipTextColor(tester, 'Failed'), AppColors.accentError);
      expect(chipFill(tester, 'Failed'), AppColors.accentError.withValues(alpha: 0.18));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a reply that could not be used says so, in the failed colour, under the text', (tester) async {
      await pumpCard(tester, _thought('Renew the passport.', reason: synthesisFailureReply), onRetrySynthesis: () {});

      final line = find.byKey(const Key('thought_synthesis_failure_7'));
      expect(line, findsOneWidget);
      expect(tester.widget<Text>(line).data, _reply);
      expect(tester.widget<Text>(line).style!.color, AppColors.accentError);
      expect(tester.getTopLeft(line).dy, greaterThan(tester.getBottomLeft(find.text('Renew the passport.')).dy - 1),
          reason: 'under the text');
      expect(find.text(_stopped), findsNothing);
    });

    testWidgets('a thought Synthesis stopped on says how often it was tried', (tester) async {
      await pumpCard(tester, _thought('Renew the passport.', reason: synthesisFailureStopped), onRetrySynthesis: () {});

      expect(tester.widget<Text>(find.byKey(const Key('thought_synthesis_failure_7'))).data, _stopped);
      expect(find.text(_reply), findsNothing);
    });

    testWidgets('Try again is the control of a failed recording, and asks for another go at this thought', (tester) async {
      var taps = 0;
      await pumpCard(tester, _thought('Renew the passport.', reason: synthesisFailureReply), onRetrySynthesis: () => taps++);

      final button = find.byKey(const Key('thought_synthesis_retry_7'));
      expect(button, findsOneWidget);
      expect(find.descendant(of: button, matching: find.text('Try again')), findsOneWidget);
      final style = tester.widget<ElevatedButton>(button).style!;
      expect(style.backgroundColor!.resolve({}), AppColors.accentError);
      expect(style.foregroundColor!.resolve({}), AppColors.onAccent);
      expect(find.descendant(of: button, matching: find.byIcon(Icons.refresh)), findsOneWidget);

      await tester.tap(button);
      await tester.pump();
      expect(taps, 1);
    });

    testWidgets('does not touch the retry of a failed recording: that card keeps Retry, and has no Try again', (tester) async {
      var recordingRetries = 0;
      await pumpCard(
        tester,
        _thought('', state: ThoughtState.failed, reason: 'Timed out.'),
        onRetry: () => recordingRetries++,
        onRetrySynthesis: () {},
      );

      expect(find.byKey(const Key('retry_button')), findsOneWidget);
      expect(find.byKey(const Key('thought_synthesis_retry_7')), findsNothing);
      expect(find.byKey(const Key('thought_synthesis_failure_7')), findsNothing);
      await tester.tap(find.byKey(const Key('retry_button')));
      expect(recordingRetries, 1);
    });

    testWidgets('a waiting thought has no failed chip, no line and no Try again', (tester) async {
      await pumpCard(tester, _thought('Renew the passport.'), onRetrySynthesis: () {});

      expect(find.text('⚠️ Failed'), findsNothing);
      expect(find.byKey(const Key('thought_synthesis_failure_7')), findsNothing);
      expect(find.byKey(const Key('thought_synthesis_retry_7')), findsNothing);
      expect(find.byKey(const Key('edit_text_button')), findsOneWidget);
    });

    testWidgets('another reason on a processed thought, or a code on a written one, is no synthesis failure', (tester) async {
      await pumpCard(tester, _thought('Renew the passport.', reason: 'Model crashed.'), onRetrySynthesis: () {});
      expect(find.text('⚠️ Failed'), findsNothing);
      expect(find.byKey(const Key('thought_synthesis_failure_7')), findsNothing);

      await pumpCard(tester, _thought('Renew the passport.', reason: synthesisFailureReply, state: ThoughtState.synthesized));
      expect(find.text('⚠️ Failed'), findsNothing);
      expect(find.byKey(const Key('thought_synthesis_failure_7')), findsNothing);
      expect(find.byKey(const Key('thought_synthesis_retry_7')), findsNothing);
    });

    testWidgets('without a way to retry the button is shown but cannot be pressed', (tester) async {
      await pumpCard(tester, _thought('Renew the passport.', reason: synthesisFailureReply));

      expect(tester.widget<ElevatedButton>(find.byKey(const Key('thought_synthesis_retry_7'))).onPressed, isNull);
    });

    testWidgets('keeps copy, delete, the recording player and Edit', (tester) async {
      final copied = <String>[];
      var deleted = 0;
      var played = 0;
      await pumpCard(
        tester,
        _thought('Renew the passport.', reason: synthesisFailureReply),
        onRetrySynthesis: () {},
        onCopy: copied.add,
        onDelete: () => deleted++,
        onPlay: () => played++,
        onEdit: (_) {},
      );

      await tester.tap(find.byKey(const Key('thought_copy_button')));
      await tester.tap(find.byKey(const Key('delete_note_button')));
      await tester.tap(find.byKey(const Key('play_audio_button')));
      expect(copied, ['Renew the passport.']);
      expect(deleted, 1);
      expect(played, 1);
      expect(find.byKey(const Key('edit_text_button')), findsOneWidget);
    });

    testWidgets('a written one keeps its pen', (tester) async {
      await pumpCard(tester, _thought('Renew the passport.', reason: synthesisFailureReply, audio: null, written: true),
          onRetrySynthesis: () {});

      expect(find.byKey(const Key('written_note_marker')), findsOneWidget);
      expect(find.byKey(const Key('thought_synthesis_retry_7')), findsOneWidget);
    });

    testWidgets('a tap on the text edits it as for any captured thought, and saving hands the text on', (tester) async {
      final edits = <String>[];
      await pumpCard(tester, _thought('Renew the passport.', reason: synthesisFailureReply),
          onRetrySynthesis: () {}, onEdit: edits.add);

      await tester.tap(find.text('Renew the passport.'));
      await tester.pump();
      expect(find.byKey(const Key('inline_edit_textfield')), findsOneWidget);
      await tester.enterText(find.byKey(const Key('inline_edit_textfield')), 'Renew the passport at once.');
      await tester.tap(find.byKey(const Key('edit_commit_save')));
      await tester.pump();

      expect(edits, ['Renew the passport at once.']);
      expect(find.text('Renew the passport at once.'), findsOneWidget);
    });

    testWidgets('the Edit button opens the editor too, and the line stays while editing', (tester) async {
      await pumpCard(tester, _thought('Renew the passport.', reason: synthesisFailureReply),
          onRetrySynthesis: () {}, onEdit: (_) {});

      await tester.tap(find.byKey(const Key('edit_text_button')));
      await tester.pump();

      expect(find.byKey(const Key('inline_edit_textfield')), findsOneWidget);
      expect(find.byKey(const Key('thought_synthesis_failure_7')), findsOneWidget);
    });
  });

  group('the card of a thought Synthesis could not write on a 360 dp phone', () {
    const long = 'Renew the passport before the trip because the form takes three weeks to come back, then book the train '
        'and ask Sam whether the staging build can wait until Monday, and write down every one of the things the '
        'landlord said about the contract so that nothing is forgotten when the lawyer calls.';

    for (final code in [synthesisFailureReply, synthesisFailureStopped]) {
      for (final scale in [1.0, 1.3]) {
        for (final text in [long, 'Passport']) {
          testWidgets('$code, text scale $scale, ${text.length > 20 ? 'a long text' : 'one word'}: nothing overflows', (tester) async {
            await pumpCard(
              tester,
              _thought(text, reason: code),
              onRetrySynthesis: () {},
              onCopy: (_) {},
              onDelete: () {},
              onPlay: () {},
              onEdit: (_) {},
              textScale: scale,
              size: const Size(360, 640),
            );

            expect(tester.takeException(), isNull);
            final line = find.byKey(const Key('thought_synthesis_failure_7'));
            final button = find.byKey(const Key('thought_synthesis_retry_7'));
            expect(line, findsOneWidget);
            expect(button, findsOneWidget);
            for (final r in [tester.getRect(line), tester.getRect(button), tester.getRect(find.text('⚠️ Failed'))]) {
              expect(r.left, greaterThanOrEqualTo(0));
              expect(r.right, lessThanOrEqualTo(360));
            }
            // The button is still inside the card, and a press on it reaches it (nothing covers it).
            expect(tester.getRect(button).right, lessThanOrEqualTo(tester.getRect(find.byType(ThoughtCard)).right));
            await tester.ensureVisible(button);
            await tester.pump();
            await tester.tap(button);
            await tester.pump();
            expect(tester.takeException(), isNull);
          });
        }
      }
    }
  });
}

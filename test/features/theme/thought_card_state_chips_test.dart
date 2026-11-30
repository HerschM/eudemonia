import 'package:eudaemonia/features/ai_processing/audio_queue_item.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/presentation/thought_card.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Round 6, decision 5: one card colour for every state; the state is told by chips, not by colour.
void main() {
  Future<void> pumpCard(WidgetTester tester, Note note, {String? session}) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ThoughtCard(note: note, synthesizedSessionLabel: session, onRetry: () {}),
        ),
      ),
    );
  }

  BoxDecoration cardDecoration(WidgetTester tester) =>
      tester.widget<Container>(find.byType(Container).first).decoration! as BoxDecoration;

  Color chipFill(WidgetTester tester, String word) {
    final chip = find.ancestor(of: find.textContaining(word), matching: find.byType(Container)).first;
    return (tester.widget<Container>(chip).decoration! as BoxDecoration).color!;
  }

  Color chipTextColor(WidgetTester tester, String word) =>
      tester.widget<Text>(find.textContaining(word)).style!.color!;

  final states = <String, Note>{
    'enqueued': Note(originalAudioPath: '/a.wav', state: ThoughtState.enqueued),
    'processed': Note(
        originalAudioPath: '/a.wav', rawText: 'x', correctedText: 'x.', state: ThoughtState.processed),
    'failed': Note(originalAudioPath: '/a.wav', state: ThoughtState.failed, failureReason: 'Timed out.'),
    'synthesized': Note(
        originalAudioPath: '/a.wav', rawText: 'x', correctedText: 'x.', state: ThoughtState.synthesized),
  };

  for (final entry in states.entries) {
    testWidgets('a ${entry.key} card has the one card colour and line colour', (tester) async {
      await pumpCard(tester, entry.value);
      final d = cardDecoration(tester);
      expect(d.color, AppColors.surface);
      expect((d.border! as Border).top.color, AppColors.borderSubtle);
    });
  }

  testWidgets('a silent recording has the same card colour', (tester) async {
    await pumpCard(
      tester,
      Note(originalAudioPath: '/a.wav', state: ThoughtState.failed, failureReason: silentRecordingMessage),
    );
    expect(cardDecoration(tester).color, AppColors.surface);
  });

  testWidgets('the waiting chip says Enqueued, in the warning colour', (tester) async {
    await pumpCard(tester, states['enqueued']!);
    expect(find.text('⏳ Enqueued'), findsOneWidget);
    expect(chipTextColor(tester, 'Enqueued'), AppColors.accentWarning);
    expect(chipFill(tester, 'Enqueued'), AppColors.accentWarning.withValues(alpha: 0.18));
  });

  testWidgets('the failed chip says Failed, in the error colour, with a Retry button', (tester) async {
    await pumpCard(tester, states['failed']!);
    expect(find.text('⚠️ Failed'), findsOneWidget);
    expect(chipTextColor(tester, 'Failed'), AppColors.accentError);
    expect(chipFill(tester, 'Failed'), AppColors.accentError.withValues(alpha: 0.18));
    expect(find.byKey(const Key('retry_button')), findsOneWidget);
  });

  testWidgets('the synthesized chip names its session, in the accent', (tester) async {
    await pumpCard(tester, states['synthesized']!, session: '#S-03');
    expect(find.text('🧩 Synthesized in #S-03'), findsOneWidget);
    expect(chipTextColor(tester, 'Synthesized'), AppColors.accentCapture);
    expect(chipFill(tester, 'Synthesized'), AppColors.accentCapture.withValues(alpha: 0.18));
  });
}

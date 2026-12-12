import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/capture/capture_status_request.dart';
import 'package:eudaemonia/features/capture/presentation/capture_view_filter.dart';
import 'package:eudaemonia/features/home/application/shell_state.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/synthesis/application/thought_synthesis_state.dart';

import 'shell_test_harness.dart';

// Round 8, decision 2: the `View` of the message that ends a manual run which failed thoughts opens the
// Capture tab under Failed ("show this thought from the first failure itself of synthesis in the failure
// folder on capture screen").
void main() {
  setUp(mockShellChannels);
  tearDown(unmockShellChannels);

  final shell = ShellHarness();

  TabController tabs(WidgetTester tester) => tester.widget<TabBar>(find.byType(TabBar)).controller!;

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  List<Note> thoughts() => [
        Note(correctedText: 'Waiting thought.', rawText: 'Waiting thought.', isRead: true, createdAt: DateTime(2026, 12, 12, 10)),
        Note(
          correctedText: 'Unwritten thought.',
          rawText: 'Unwritten thought.',
          isRead: true,
          failureReason: synthesisFailureReply,
          createdAt: DateTime(2026, 12, 12, 9),
        ),
      ];

  testWidgets('a request for Failed brings the Capture tab to the front from the Synthesis tab, under Failed', (tester) async {
    await shell.pump(tester, notes: thoughts(), initialIndex: 1);
    expect(tabs(tester).index, 1);
    expect(shell.container.read(selectedShellTabProvider), ShellTab.synthesis);

    shell.container.read(captureStatusRequestProvider.notifier).request(CaptureStatusFilter.failed);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(tabs(tester).index, 0);
    expect(find.byKey(const Key('capture_view_title')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('capture_view_title'))).data, 'Failed');
    expect(find.text('Unwritten thought.'), findsOneWidget);
    expect(find.text('Waiting thought.'), findsNothing);
    expect(shell.container.read(captureStatusRequestProvider), isNull, reason: 'consumed by the Capture screen');
    await unmount(tester);
  });

  testWidgets('already on Capture, the same request only changes the view', (tester) async {
    await shell.pump(tester, notes: thoughts(), initialIndex: 0);
    expect(find.text('Waiting thought.'), findsOneWidget);

    shell.container.read(captureStatusRequestProvider.notifier).request(CaptureStatusFilter.failed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(tabs(tester).index, 0);
    expect(find.text('Waiting thought.'), findsNothing);
    expect(find.text('Unwritten thought.'), findsOneWidget);
    await unmount(tester);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/core/logger/app_logger.dart';
import 'package:eudaemonia/features/ai_processing/audio_queue_service.dart';
import 'package:eudaemonia/features/capture/capture_status_request.dart';
import 'package:eudaemonia/features/home/application/shell_state.dart';
import 'package:eudaemonia/features/home/presentation/pipeline_hud_modal.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notices/application/notice_log.dart';
import 'package:eudaemonia/features/notices/application/notice_log_store.dart';
import 'package:eudaemonia/features/notices/application/notices.dart';
import 'package:eudaemonia/features/notices/domain/app_notice.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_runner.dart';
import 'package:eudaemonia/features/synthesis/application/thought_synthesis_state.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_session_store.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_cluster.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';

import '../home/shell_test_harness.dart';
import 'notice_test_support.dart';

class _QuietLogger extends AppLogger {
  @override
  Future<void> info(String message) async {}

  @override
  Future<void> warning(String message) async {}

  @override
  Future<void> error(String message, {dynamic error, StackTrace? stackTrace}) async {}
}

/// Takes the runs asked for and ends none of them.
class _Runner implements SynthesisRunner {
  int runs = 0;

  @override
  Future<SynthesisRunResult> run({required bool manual}) async {
    runs++;
    return SynthesisRunResult.nothingToDo;
  }

  @override
  Future<void> stopRewrite(String clusterId) async {}

  @override
  bool get isRunning => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

// Round 8, decision 5: the status chip is the notification icon and its sheet is the one list of
// messages. A red dot on the chip while a failure has not been seen; opening the sheet sees them all.
void main() {
  setUp(mockShellChannels);
  tearDown(unmockShellChannels);

  final shell = ShellHarness();
  late _Runner runner;
  late InMemoryNoticeLogStore store;

  final chip = find.byKey(const Key('top_ai_pipeline_pill'));
  final dot = find.byKey(const Key('top_ai_pipeline_message_dot'));
  final unreadDot = find.byKey(const Key('top_ai_pipeline_unread_dot'));

  SynthesisCluster journalNote() => SynthesisCluster(
        clusterId: 'c1',
        sequenceNumber: '#S-01',
        folder: 'Work',
        synthesizedContent: '**Title**\n\n- A point.',
        sessionStart: DateTime(2026, 12, 12, 9),
        sessionEnd: DateTime(2026, 12, 12, 9),
        sessionDuration: Duration.zero,
        originNotes: [
          SynthesisOriginNote(id: 1, formattedSequence: '#01', cleanedText: 'A point.', timestamp: DateTime(2026, 12, 12, 9)),
        ],
        isUnread: false,
      );

  Note failedThought(String text) =>
      Note(rawText: text, correctedText: text, state: ThoughtState.processed, failureReason: synthesisFailureReply, isRead: true);

  Future<void> pumpShell(
    WidgetTester tester, {
    List<AppNotice> events = const [],
    List<Note> notes = const [],
    List<SynthesisCluster> clusters = const [],
    int initialIndex = 0,
  }) async {
    runner = _Runner();
    store = InMemoryNoticeLogStore(NoticeLogState(events: events).encode());
    await shell.pump(
      tester,
      notes: notes,
      clusters: clusters,
      initialIndex: initialIndex,
      overrides: [
        noticeLogStoreProvider.overrideWithValue(store),
        appLoggerProvider.overrideWithValue(_QuietLogger()),
        synthesisSessionStoreProvider.overrideWithValue(SynthesisSessionStore()),
        synthesisRunnerProvider.overrideWithValue(runner),
      ],
    );
    await tester.pump(const Duration(milliseconds: 100));
  }

  Future<void> openSheet(WidgetTester tester) async {
    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(find.byType(PipelineHudModal), findsOneWidget);
  }

  Future<void> closeSheet(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('close_pipeline_hud_button')));
    await tester.pumpAndSettle();
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  AppNotice failedRewrite({DateTime? time}) => rewriteNotice('c1', time: time);

  group('the sheet', () {
    testWidgets('with nothing to say it has no Messages section, and keeps every line it had', (tester) async {
      await pumpShell(tester);
      await openSheet(tester);

      expect(find.text('Messages'), findsNothing);
      expect(find.text('Mind Pipeline Status'), findsOneWidget);
      expect(find.text('Stage 1: Capture'), findsOneWidget);
      expect(find.text('Stage 2: Synthesis'), findsOneWidget);
      expect(find.byKey(const Key('hud_memory_telemetry')), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('Messages comes first, above the stage tiles, and lists the messages of the app', (tester) async {
      await pumpShell(tester, events: [failedRewrite()], notes: [failedThought('Unwritten.')], clusters: [journalNote()]);
      await openSheet(tester);

      expect(find.text('Messages'), findsOneWidget);
      // TASK-163 (the user, 2026-12-14): a note's label reads #N-NN and the older words are gone.
      expect(find.text('#N-01 could not be rewritten as Journal entry. It is unchanged.'), findsOneWidget);
      expect(find.text('1 thought could not be written into a note.'), findsOneWidget);
      expect(tester.getTopLeft(find.text('Messages')).dy, lessThan(tester.getTopLeft(find.text('Stage 1: Capture')).dy));
      expect(tester.getBottomLeft(find.byKey(const Key('notice_row_failedThoughts'))).dy,
          lessThan(tester.getTopLeft(find.text('Stage 1: Capture')).dy));
      await unmount(tester);
    });

    testWidgets('unread notes are listed too, as information with no dismiss', (tester) async {
      await pumpShell(tester, clusters: [journalNote().copyWith(isUnread: true)]);
      await openSheet(tester);

      expect(find.text('1 note you have not read yet.'), findsOneWidget);
      expect(find.byKey(const Key('notice_dismiss_unreadNotes')), findsNothing);
      await unmount(tester);
    });

    testWidgets('a message dismissed with × is gone, and stays gone on the next opening', (tester) async {
      await pumpShell(tester, events: [failedRewrite()]);
      await openSheet(tester);

      await tester.tap(find.byKey(const Key('notice_dismiss_rewrite:c1')));
      await tester.pumpAndSettle();

      expect(find.text('Messages'), findsNothing, reason: 'the last message was dismissed: no section');
      await closeSheet(tester);
      await openSheet(tester);
      expect(find.text('Messages'), findsNothing);
      expect(shell.container.read(noticeLogProvider).events, isEmpty);
      await unmount(tester);
    });
  });

  group('the chip', () {
    testWidgets('has no dot while nothing failed or every failure was seen', (tester) async {
      await pumpShell(tester, clusters: [journalNote().copyWith(isUnread: true)]);

      expect(dot, findsNothing, reason: 'unread notes are information: no red dot');
      await unmount(tester);
    });

    testWidgets('shows a red dot and says how many messages while a failure was not seen', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpShell(tester, events: [failedRewrite()], notes: [failedThought('Unwritten.')]);

      expect(dot, findsOneWidget);
      expect((tester.widget<Container>(dot).decoration! as BoxDecoration).color, isNot(Colors.transparent));
      expect(find.bySemanticsLabel('In sync, 2 messages'), findsOneWidget);
      expect(find.byTooltip('In sync'), findsOneWidget, reason: 'the tooltip keeps the plain state');
      semantics.dispose();
      await unmount(tester);
    });

    testWidgets('one message says "1 message"', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpShell(tester, events: [failedRewrite()]);

      expect(find.bySemanticsLabel('In sync, 1 message'), findsOneWidget);
      semantics.dispose();
      await unmount(tester);
    });

    testWidgets('does not grow or move: the circle stays 44 dp with the dot', (tester) async {
      await pumpShell(tester);
      final before = tester.getRect(find.byKey(const Key('top_ai_pipeline_circle')));
      await unmount(tester);

      await pumpShell(tester, events: [failedRewrite()]);

      expect(dot, findsOneWidget);
      expect(tester.getRect(find.byKey(const Key('top_ai_pipeline_circle'))), before);
      final circle = tester.getRect(find.byKey(const Key('top_ai_pipeline_circle')));
      expect(circle.contains(tester.getRect(dot).topLeft) && circle.contains(tester.getRect(dot).bottomRight), isTrue,
          reason: 'the dot is inside the circle');
      await unmount(tester);
    });

    testWidgets('the dot goes after the sheet was opened; the messages stay, and a new failure brings it back', (tester) async {
      await pumpShell(tester, events: [failedRewrite()], notes: [failedThought('Unwritten.')]);
      expect(dot, findsOneWidget);

      await openSheet(tester);
      await closeSheet(tester);

      expect(dot, findsNothing);
      expect(shell.container.read(noticesProvider), hasLength(2), reason: 'seen is not dismissed');
      await openSheet(tester);
      expect(find.text('Messages'), findsOneWidget);
      await closeSheet(tester);

      shell.container.read(noticeLogProvider.notifier).add(rewriteNotice('c2', label: '#S-02'));
      await tester.pump();
      await tester.pump();
      expect(dot, findsOneWidget);
      await unmount(tester);
    });

    testWidgets('a failure that arrives while the sheet is open is seen at once', (tester) async {
      await pumpShell(tester);
      await openSheet(tester);

      shell.container.read(noticeLogProvider.notifier).add(failedRewrite());
      await tester.pumpAndSettle();
      expect(find.text('#N-01 could not be rewritten as Journal entry. It is unchanged.'), findsOneWidget);

      await closeSheet(tester);
      expect(dot, findsNothing);
      await unmount(tester);
    });

    // User decision 2026-12-13: "I don't see the top left icon unread dots at least".
    testWidgets('shows the dot of an unread note while a note is not read and nothing failed, and says how many',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpShell(tester, clusters: [journalNote().copyWith(isUnread: true)]);

      expect(unreadDot, findsOneWidget);
      expect((tester.widget<Container>(unreadDot).decoration! as BoxDecoration).color, AppColors.unreadDot);
      expect(find.bySemanticsLabel('In sync, 1 unread note'), findsOneWidget);
      final circle = tester.getRect(find.byKey(const Key('top_ai_pipeline_circle')));
      expect(circle.width, 44);
      expect(
          circle.contains(tester.getRect(unreadDot).topLeft) && circle.contains(tester.getRect(unreadDot).bottomRight),
          isTrue,
          reason: 'the dot is inside the circle');
      semantics.dispose();
      await unmount(tester);
    });

    testWidgets('no unread dot while every note is read', (tester) async {
      await pumpShell(tester, clusters: [journalNote()]);

      expect(unreadDot, findsNothing);
      await unmount(tester);
    });

    testWidgets('the unread dot stays after the sheet was opened and goes when the note is read', (tester) async {
      await pumpShell(tester, clusters: [journalNote().copyWith(isUnread: true)]);

      await openSheet(tester);
      await closeSheet(tester);
      expect(unreadDot, findsOneWidget, reason: 'seeing the list is not reading the note');

      shell.container.read(synthesisRepositoryProvider.notifier).markClusterAsRead('c1');
      await tester.pump();
      await tester.pump();
      expect(unreadDot, findsNothing);
      await unmount(tester);
    });

    testWidgets('a failure not seen yet takes the corner; once it was seen the unread dot is there', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpShell(tester, events: [failedRewrite()], clusters: [journalNote().copyWith(isUnread: true)]);

      expect(dot, findsOneWidget);
      expect(unreadDot, findsNothing, reason: 'one dot at a time: the failure first');
      expect(find.bySemanticsLabel('In sync, 1 message, 1 unread note'), findsOneWidget);

      await openSheet(tester);
      await closeSheet(tester);
      expect(dot, findsNothing);
      expect(unreadDot, findsOneWidget);
      semantics.dispose();
      await unmount(tester);
    });
  });

  group('the actions', () {
    testWidgets('View of the failed thoughts opens Capture under Failed and closes the sheet', (tester) async {
      await pumpShell(tester, notes: [failedThought('Unwritten thought.')], clusters: [journalNote()], initialIndex: 1);
      expect(shell.container.read(selectedShellTabProvider), ShellTab.synthesis);
      await openSheet(tester);

      await tester.tap(find.byKey(const Key('notice_action_failedThoughts')));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }

      expect(find.byType(PipelineHudModal), findsNothing);
      expect(shell.container.read(selectedShellTabProvider), ShellTab.capture);
      expect(tester.widget<Text>(find.byKey(const Key('capture_view_title'))).data, 'Failed');
      expect(find.text('Unwritten thought.'), findsOneWidget);
      expect(shell.container.read(captureStatusRequestProvider), isNull, reason: 'consumed by the Capture screen');
      await unmount(tester);
    });

    testWidgets('View of the unread notes opens Synthesis under Unread and closes the sheet', (tester) async {
      await pumpShell(tester, clusters: [
        journalNote().copyWith(isUnread: true),
        journalNote().copyWith(clusterId: 'c2', sequenceNumber: '#S-02', synthesizedContent: '**Read one**\n\n- x'),
      ]);
      await openSheet(tester);

      await tester.tap(find.byKey(const Key('notice_action_unreadNotes')));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }

      expect(find.byType(PipelineHudModal), findsNothing);
      expect(shell.container.read(selectedShellTabProvider), ShellTab.synthesis);
      expect(find.text('Unread · All notes'), findsOneWidget);
      expect(find.text('Title'), findsOneWidget);
      expect(find.text('Read one'), findsNothing, reason: 'only the unread note is listed');
      await unmount(tester);
    });

    testWidgets('Try again of a failed rewrite asks for the same rewrite and takes the message away', (tester) async {
      await pumpShell(tester, events: [failedRewrite()], clusters: [journalNote()]);
      await openSheet(tester);

      await tester.tap(find.byKey(const Key('notice_action_rewrite:c1')));
      await tester.pumpAndSettle();

      final note = shell.container.read(synthesisRepositoryProvider).single;
      expect(note.appliedStyleId, 'journal');
      expect(note.isReprocessing, isTrue);
      expect(runner.runs, 1);
      expect(find.text('#N-01 could not be rewritten as Journal entry. It is unchanged.'), findsNothing);
      await unmount(tester);
    });

    testWidgets('Try again of a failed run starts a manual run and closes the sheet', (tester) async {
      await pumpShell(tester, events: [AppNotice.runFailed(time: DateTime(2026, 12, 12, 10))]);
      await openSheet(tester);
      expect(find.text('Synthesis stopped before it finished. What was waiting is still waiting.'), findsOneWidget);

      await tester.tap(find.byKey(const Key('notice_action_run')));
      await tester.pumpAndSettle();

      expect(find.byType(PipelineHudModal), findsNothing);
      expect(runner.runs, 1);
      await tester.pump(const Duration(seconds: 5));
      await unmount(tester);
    });
  });

  group('on a 360 x 640 phone', () {
    final events = [
      rewriteNotice('c1', label: '#S-12 · 23/11', styleLabel: 'A rather long style label'),
      rewriteNotice('c2', label: '#S-13 · 23/11', kind: RewriteFailureKind.tooLong),
      AppNotice.runFailed(time: DateTime(2026, 12, 12, 10)),
    ];

    for (final scale in [1.0, 1.3]) {
      testWidgets('six messages at text scale $scale: no overflow, and the sheet scrolls to its last line', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpShell(
          tester,
          events: events,
          notes: [failedThought('One.'), failedThought('Two.')],
          clusters: [journalNote().copyWith(isUnread: true)],
        );
        tester.view.physicalSize = const Size(360, 640);
        await tester.pump();
        shell.container.read(failedQueueCountProvider.notifier).setCount(2);
        await tester.pump();
        await openSheet(tester);

        expect(tester.takeException(), isNull);
        expect(shell.container.read(noticesProvider), hasLength(6));
        // The last line is below the screen until the sheet is scrolled.
        expect(tester.getTopLeft(find.byKey(const Key('hud_memory_telemetry'))).dy, greaterThan(640));
        await tester.scrollUntilVisible(find.byKey(const Key('hud_memory_telemetry')), 80,
            scrollable: find.descendant(of: find.byType(PipelineHudModal), matching: find.byType(Scrollable)).first);
        expect(find.byKey(const Key('hud_memory_telemetry')), findsOneWidget);
        expect(tester.takeException(), isNull);
        await unmount(tester);
      });
    }
  });
}

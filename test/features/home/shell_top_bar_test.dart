import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/home/application/pipeline_status.dart';
import 'package:eudaemonia/features/home/presentation/pipeline_hud_modal.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/settings/settings_screen.dart';

import 'shell_test_harness.dart';

/// User decision 16 (2026-11-28): no app title; the pipeline chip, the Capture | Synthesis tabs and
/// the Settings gear share one row under the status bar.
void main() {
  setUp(mockShellChannels);
  tearDown(unmockShellChannels);

  final shell = ShellHarness();

  // Twelve unread thoughts and twelve unread notes: two-digit counts on both tabs.
  List<Note> unreadThoughts() => [for (var i = 0; i < 12; i++) Note(correctedText: 'Thought $i', state: ThoughtState.processed)];
  final unreadNotes = [for (var i = 1; i <= 12; i++) shellTestCluster(i, unread: true)];

  // Round 6, decision 6: the chip is symbols only; its states are told apart by tooltip and
  // semantic label (`In sync`, `N in pipeline`, `Synthesizing`), no longer by the texts
  // `In Sync ▾`, `N in Pipeline ▾` and `Synthesizing…`.
  const states = <String, PipelineStatus>{
    'In sync': PipelineStatus(),
    '12 in pipeline': PipelineStatus(readyThoughts: 12),
    'Synthesizing': PipelineStatus(synthesizing: true),
  };

  final chipFinder = find.byKey(const Key('top_ai_pipeline_pill'));
  final chipCircle = find.byKey(const Key('top_ai_pipeline_circle'));
  final gearFinder = find.byKey(const Key('settings_gear_button'));
  final gearCircle = find.byKey(const Key('settings_gear_circle'));

  for (final entry in states.entries) {
    testWidgets('the top row fits 360 dp with the chip "${entry.key}" and two-digit counts, evenly laid out',
        (tester) async {
      final realFont = await loadRealFonts();
      await shell.pump(tester, notes: unreadThoughts(), clusters: unreadNotes, status: entry.value, initialIndex: 0);

      expect(find.text('Eudae'), findsNothing);
      expect(find.byType(AppBar), findsNothing);
      // TASK-160 (the user, 2026-12-13, point 3): the screens are named Thoughts and Notes.
      expect(find.text('Thoughts (12)'), findsOneWidget);
      expect(find.text('Notes (12)'), findsOneWidget);
      expect(find.byTooltip(entry.key), findsOneWidget);
      // No words in the chip.
      expect(find.descendant(of: chipFinder, matching: find.textContaining(RegExp('[A-Za-z]'))), findsNothing);

      final chip = tester.getRect(chipFinder);
      final circle = tester.getRect(chipCircle);
      final tabs = tester.getRect(find.byType(TabBar));
      final gear = tester.getRect(gearFinder);
      final gearDisc = tester.getRect(gearCircle);

      // Left to right, in the screen, not touching each other.
      expect(chip.left, greaterThanOrEqualTo(0));
      expect(chip.right, lessThanOrEqualTo(tabs.left));
      expect(tabs.right, lessThanOrEqualTo(gear.left));
      expect(gear.right, lessThanOrEqualTo(360));
      // One row under the status bar, on one centre line.
      expect(tabs.top, lessThan(60));
      expect(circle.center.dy, closeTo(tabs.center.dy, 0.5));
      expect(gearDisc.center.dy, closeTo(tabs.center.dy, 0.5));
      expect(chip.center.dy, closeTo(tabs.center.dy, 0.5));
      expect(gear.center.dy, closeTo(tabs.center.dy, 0.5));

      // Symmetric: chip and gear are the same 44 dp circle, 12 dp from their screen edges, and the
      // gaps either side of the 44 dp tab pill are equal.
      expect(circle.size, const Size(44, 44));
      expect(gearDisc.size, const Size(44, 44));
      expect(tester.getSize(find.ancestor(of: find.byType(TabBar), matching: find.byType(Container)).first).height, 44);
      expect(circle.left, closeTo(12, 0.01));
      expect(360 - gearDisc.right, closeTo(12, 0.01));
      expect(tabs.left - circle.right, closeTo(gearDisc.left - tabs.right, 0.01));

      // Tap targets of at least 48 x 48.
      for (final target in [chip, gear]) {
        expect(target.width, greaterThanOrEqualTo(48));
        expect(target.height, greaterThanOrEqualTo(48));
      }

      // The tab labels sit inside their tab and, set in the phone's font, keep their full size.
      for (final label in ['Thoughts (12)', 'Notes (12)']) {
        final text = find.text(label);
        final drawn = tester.getRect(text);
        final tab = tester.getRect(find.widgetWithText(Tab, label));
        expect(drawn.left, greaterThanOrEqualTo(tab.left));
        expect(drawn.right, lessThanOrEqualTo(tab.right));
        if (realFont) {
          expect(drawn.width / tester.getSize(text).width, greaterThan(0.99), reason: '$label is not scaled down');
        }
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the chip is the same size at the same place in all three states', (tester) async {
    final rects = <String, (Rect, Rect)>{};
    for (final entry in states.entries) {
      await shell.pump(tester, status: entry.value);
      rects[entry.key] = (tester.getRect(chipFinder), tester.getRect(chipCircle));
    }
    expect(rects['12 in pipeline'], rects['In sync']);
    expect(rects['Synthesizing'], rects['In sync']);
  });

  testWidgets('the chip shows the still spark, a bolt with the count badge in its box, or the turning spark', (tester) async {
    await shell.pump(tester, status: const PipelineStatus());
    // Round 7, decision 4: in sync, the chip shows the pipeline spark standing still, not a tick.
    expect(find.descendant(of: chipCircle, matching: find.byKey(const Key('top_ai_pipeline_idle_spark'))), findsOneWidget);
    expect(find.descendant(of: chipCircle, matching: find.byKey(const Key('thinking_spark'))), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_outline), findsNothing);
    expect(find.descendant(of: chipCircle, matching: find.byType(Text)), findsNothing);
    expect(tester.hasRunningAnimations, isFalse, reason: 'the spark is still while everything is in sync');
    expect(tester.widget<Transform>(find.byKey(const Key('thinking_spark_rotation'))).transform, Matrix4.identity());

    for (final count in [3, 42]) {
      await shell.pump(tester, status: PipelineStatus(readyThoughts: count));
      final circle = tester.getRect(chipCircle);
      expect(find.descendant(of: chipCircle, matching: find.byIcon(Icons.bolt)), findsOneWidget);
      final badge = tester.getRect(find.descendant(of: chipCircle, matching: find.text('$count')));
      expect(circle.contains(badge.topLeft) && circle.contains(badge.bottomRight), isTrue, reason: 'badge inside the box');
      expect(badge.center.dx, greaterThan(circle.center.dx), reason: 'at the right');
      expect(badge.center.dy, lessThan(circle.center.dy), reason: 'at the top');
      expect(circle.size, const Size(44, 44), reason: 'the badge does not grow the chip');
    }

    await shell.pump(tester, status: const PipelineStatus(synthesizing: true));
    expect(find.descendant(of: chipCircle, matching: find.byKey(const Key('thinking_spark'))), findsOneWidget);
    expect(find.byKey(const Key('top_ai_pipeline_idle_spark')), findsNothing);
    expect(tester.hasRunningAnimations, isTrue, reason: 'the spark turns while synthesizing');
    final turning = tester.widget<Transform>(find.byKey(const Key('thinking_spark_rotation'))).transform;
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.widget<Transform>(find.byKey(const Key('thinking_spark_rotation'))).transform, isNot(turning));
    expect(find.descendant(of: chipCircle, matching: find.byType(Text)), findsNothing);
  });

  testWidgets('the chip says its state to a screen reader', (tester) async {
    final semantics = tester.ensureSemantics();
    for (final entry in states.entries) {
      await shell.pump(tester, status: entry.value);
      expect(find.bySemanticsLabel(entry.key), findsOneWidget, reason: entry.key);
    }
    semantics.dispose();
  });

  testWidgets('the chip still opens the status sheet and the gear still opens Settings', (tester) async {
    await shell.pump(tester, status: const PipelineStatus());

    await tester.tap(find.byKey(const Key('top_ai_pipeline_pill')));
    await tester.pumpAndSettle();
    expect(find.byType(PipelineHudModal), findsOneWidget);

    await tester.tapAt(const Offset(180, 20)); // the scrim above the sheet
    await tester.pumpAndSettle();
    expect(find.byType(PipelineHudModal), findsNothing);

    await tester.tap(find.byKey(const Key('settings_gear_button')));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
  });

  testWidgets('the tabs keep switching stages', (tester) async {
    await shell.pump(tester, clusters: [shellTestCluster(1)]);
    await tester.tap(find.text('Notes'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('synthesis_mode_toggle')), findsOneWidget);
    await tester.tap(find.text('Thoughts'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('synthesis_mode_toggle')), findsNothing);
  });

  testWidgets('the pages start right under the top row: the status bar height is not left out twice', (tester) async {
    tester.view.padding = const FakeViewPadding(top: 48);
    addTearDown(tester.view.resetPadding);
    await shell.pump(tester);

    final topRowBottom = tester.getRect(find.byKey(const Key('top_ai_pipeline_pill'))).bottom;
    final viewBarTop = tester.getRect(find.byKey(const Key('capture_view_title'))).top;
    expect(viewBarTop - topRowBottom, lessThan(40), reason: 'no second status-bar gap above the Capture view bar');
  });
}

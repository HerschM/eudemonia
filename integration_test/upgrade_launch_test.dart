// Upgrade check, step 3 (TASK-148): the real app, started the way a user starts it, on the data of the
// Google Play build. Run it after `upgrade_verify_test.dart` (see `integration_test/UPGRADE_CHECK.md`: that
// test needs the two thoughts of the old data to be still waiting, and this one starts the real automatic
// trigger, which writes them). It calls `main()` of `lib/main.dart` as the other integration tests do not
// (they build their own container); there is no smaller correct way to see the first screen.
//
// It pumps until the first screen of the app is drawn and asserts that:
//   - no exception was thrown while the app started on the upgraded data (every frame's exception is taken
//     with `tester.takeException`, and an error that escapes into the test zone fails the test by itself);
//   - the introduction is not shown (`FirstRunGate` decided for the app, not for `IntroductionView`);
//   - the Synthesis tab lists the old notes: the title of every note of the manifest (as the app holds the note
//     now; when a run rewrote it already, that is reported) is on the screen, scrolling the list to find it;
// then keeps pumping for `UPGRADE_LAUNCH_HOLD_SECONDS` (default 40) with the app running, so that what
// the trigger starts 20 seconds after the launch (two thoughts wait and the threshold is 2) is seen not to
// throw, and leaves the app running (`--keep-app-running`). What the run then does is in the device's log
// (`adb logcat -s flutter`); this test does not wait for it.
//
// Before running it grant the app its permissions, or Android asks for them over the first screen and the
// test cannot answer:
//   adb shell pm grant org.hashilabs.eudaemonia android.permission.RECORD_AUDIO
//   adb shell pm grant org.hashilabs.eudaemonia android.permission.POST_NOTIFICATIONS
import 'dart:convert';
import 'dart:io';

import 'package:eudaemonia/features/home/presentation/main_navigation_shell.dart';
import 'package:eudaemonia/features/introduction/presentation/introduction_view.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';
import 'package:eudaemonia/features/synthesis/presentation/note_row.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_texts.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_view.dart';
import 'package:eudaemonia/main.dart' as app;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';

import 'support/upgrade_support.dart';

const int _holdSeconds = int.fromEnvironment('UPGRADE_LAUNCH_HOLD_SECONDS', defaultValue: 40);

const String _launchReportName = 'upgrade_launch_report.json';

void _log(String line) {
  // ignore: avoid_print
  print('UPGRADE_LAUNCH|$line');
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Upgrade launch: the real app on the data of Google Play build 3',
      timeout: const Timeout(Duration(minutes: 60)), (tester) async {
    final external = (await getExternalStorageDirectory())!;
    final manifestFile = File('${external.path}/$upgradeManifestName');
    final reportFile = File('${external.path}/$_launchReportName');
    final report = UpgradeReport();
    if (!manifestFile.existsSync()) {
      report.fail('manifest', 'present', expected: manifestFile.path, actual: 'missing');
      report.write(reportFile, {});
      fail('${manifestFile.path} is missing: the data of the old build is not on this emulator.');
    }
    final manifest = readManifest(manifestFile);
    final mSessions = asJsonList(manifest['sessions']);

    final exceptions = <String>[];
    void takeExceptions(String when) {
      Object? e;
      while ((e = tester.takeException()) != null) {
        exceptions.add('$when: $e');
        _log('exception|$when|$e');
      }
    }

    // `main()` is `void main() async`: its future is not visible; the pumps below wait for what it draws.
    app.main();
    final launched = Stopwatch()..start();
    var shellShown = false;
    var listShown = false;
    while (launched.elapsed < const Duration(seconds: 120)) {
      await tester.pump(const Duration(milliseconds: 250));
      takeExceptions('start-up');
      shellShown = find.byType(MainNavigationShell).evaluate().isNotEmpty;
      listShown = find.byType(NoteRow).evaluate().isNotEmpty;
      if (shellShown && (listShown || mSessions.isEmpty)) break;
    }
    report.durations['firstScreenSeconds'] = launched.elapsed.inSeconds;
    report.expectTrue('launch', 'the app shell is drawn', shellShown, detail: 'no MainNavigationShell after ${launched.elapsed.inSeconds} s');
    report.expectTrue('launch', 'the introduction is not shown', find.byType(IntroductionView).evaluate().isEmpty,
        detail: 'IntroductionView is on the screen', reason: 'an update never gets the introduction by itself (first_run_step.dart)');
    report.expectTrue('launch', 'the Synthesis tab lists notes', listShown || mSessions.isEmpty,
        detail: 'no NoteRow on the screen after ${launched.elapsed.inSeconds} s: the app did not open on Synthesis, or the notes did not load');

    if (shellShown) {
      final container = ProviderScope.containerOf(tester.element(find.byType(MainNavigationShell)));
      final notesNow = {for (final s in container.read(synthesisRepositoryProvider)) s.clusterId: s};
      // The verify test, which runs before this one, writes the two waiting thoughts into notes: its
      // report then holds the number of notes it left. Without that report, the manifest's number.
      var expectedNotes = mSessions.length;
      final verifyReport = File('${external.path}/$upgradeReportName');
      if (verifyReport.existsSync()) {
        final counts = (jsonDecode(verifyReport.readAsStringSync()) as Map<String, Object?>)['counts'];
        final left = counts is Map ? counts['notes'] : null;
        if (left is int) expectedNotes = left;
      }
      report.expectEqual('launch', 'the app holds the notes the earlier steps left', expectedNotes, notesNow.length,
          reason: 'an automatic run only starts 20 s after the launch; a difference this early is lost or doubled data');
      final list = find.descendant(of: find.byType(SynthesisView), matching: find.byType(ListView));
      for (final m in mSessions) {
        final now = notesNow[m['clusterId']];
        final label = 'note ${m['sequenceNumber']}';
        if (now == null) {
          report.fail('titles', label, expected: 'present in the app', actual: 'missing');
          continue;
        }
        final oldTitle = noteListTitle(m['synthesizedContent'] as String);
        final title = noteListTitle(now.synthesizedContent);
        if (title != oldTitle) report.info('titles', label, 'rewritten before the check: was "$oldTitle", is "$title"');
        var found = false;
        if (list.evaluate().isNotEmpty) {
          await tester.drag(list.first, const Offset(0, 6000));
          await tester.pump(const Duration(milliseconds: 200));
          for (var step = 0; step < 80 && !found; step++) {
            found = find.text(title).evaluate().isNotEmpty;
            if (found) break;
            await tester.drag(list.first, const Offset(0, -280));
            await tester.pump(const Duration(milliseconds: 120));
            takeExceptions('scrolling');
          }
        }
        report.expectTrue('titles', '$label "$title" is on the Synthesis tab', found,
            detail: 'the title text was not found in the list (scrolled to the end)');
      }
      if (list.evaluate().isNotEmpty) {
        await tester.drag(list.first, const Offset(0, 6000));
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    // The app keeps running for a while, so that the first automatic start is seen not to throw.
    final hold = Stopwatch()..start();
    while (hold.elapsed < const Duration(seconds: _holdSeconds)) {
      await tester.pump(const Duration(milliseconds: 500));
      takeExceptions('running');
    }
    report.expectEqual('launch', 'exceptions during start-up and the first ${_holdSeconds}s', <String>[], exceptions);
    report.write(reportFile, {'notesInManifest': mSessions.length});
    _log('report|${reportFile.path}: ${report.summary()}');
    expect(report.failures, isEmpty, reason: report.summary());
  });
}

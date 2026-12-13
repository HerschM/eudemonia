import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/hints/application/tips_tour.dart';
import 'package:eudaemonia/features/hints/domain/hint.dart';
import 'package:eudaemonia/features/home/application/shell_state.dart';

/// The tips as a guided tour (TASK-157, user decision 2026-12-13): the order and numbering of the tips,
/// and the tour's state: kept in memory, started and moved on by the tips, ended by the user changing tabs.
void main() {
  group('the order and the numbers of the tips', () {
    test('the tip after one is the next of the hints, in the order they are offered; none after the last', () {
      for (var i = 0; i < Hint.values.length - 1; i++) {
        expect(tipAfter(Hint.values[i]), Hint.values[i + 1], reason: Hint.values[i].id);
      }
      expect(tipAfter(Hint.values.last), isNull);
      // The sequence of the Capture tips ends where Synthesis begins.
      expect(tipAfter(Hint.appWasClosed), Hint.automaticSynthesis);
    });

    test('a tip is numbered from 1 in that order, out of as many as there are hints', () {
      expect(tipCount, Hint.values.length);
      expect(tipCount, 10);
      expect(tipNumber(Hint.firstThought), 1);
      expect(tipNumber(Hint.firstNote), 4);
      expect(tipNumber(Hint.values.last), tipCount);
      expect([for (final h in Hint.values) tipNumber(h)], [for (var i = 1; i <= tipCount; i++) i]);
    });

    test('a screen of the hints is a tab of the shell', () {
      expect(shellTabOf(HintScreen.capture), ShellTab.capture);
      expect(shellTabOf(HintScreen.synthesis), ShellTab.synthesis);
    });
  });

  group('the tour', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer();
      addTearDown(container.dispose);
    });

    Hint? tip() => container.read(tipsTourProvider);
    ShellTab? tab() => container.read(selectedShellTabProvider);
    TipsTourNotifier tour() => container.read(tipsTourProvider.notifier);

    test('is off at first', () {
      expect(tip(), isNull);
    });

    test('start shows the tip and selects the tab of its screen', () {
      tour().start(Hint.firstNote);
      expect(tip(), Hint.firstNote);
      expect(tab(), ShellTab.synthesis);

      tour().start(Hint.firstThought);
      expect(tip(), Hint.firstThought);
      expect(tab(), ShellTab.capture);
    });

    test('start sets the tip first and selects the tab after it: the tour does not end itself', () {
      final seenWhenTabSelected = <Hint?>[];
      container.listen(selectedShellTabProvider, (_, _) => seenWhenTabSelected.add(tip()));
      tour().start(Hint.mergeNotes);
      expect(seenWhenTabSelected, [Hint.mergeNotes], reason: 'the tip was set when the tab was selected');
      expect(tip(), Hint.mergeNotes);
    });

    test('next moves to the tip after, and from the last tip of Capture crosses to Synthesis', () {
      tour().start(Hint.firstThought);
      tour().next();
      expect(tip(), Hint.appWasClosed);
      expect(tab(), ShellTab.capture);

      tour().next();
      expect(tip(), Hint.automaticSynthesis);
      expect(tab(), ShellTab.synthesis, reason: 'the tab of the next tip is selected');
      expect(tip(), isNotNull, reason: 'crossing the tabs does not end the tour');

      tour().next();
      expect(tip(), Hint.firstNote);
      expect(tab(), ShellTab.synthesis);
    });

    test('next on the last tip ends the tour; the tab stays where it is', () {
      tour().start(Hint.values.last);
      expect(tab(), ShellTab.synthesis);
      tour().next();
      expect(tip(), isNull);
      expect(tab(), ShellTab.synthesis);
    });

    test('next with no tour on does nothing, and selects no tab', () {
      tour().next();
      expect(tip(), isNull);
      expect(tab(), isNull);
    });

    test('end ends the tour and leaves the tab', () {
      tour().start(Hint.firstNote);
      tour().end();
      expect(tip(), isNull);
      expect(tab(), ShellTab.synthesis);
    });

    test('ends by itself when the user changes to a tab that is not the tip\'s screen', () {
      tour().start(Hint.firstNote);
      container.read(selectedShellTabProvider.notifier).select(ShellTab.capture);
      expect(tip(), isNull);
    });

    test('a tab selected again, or the tip\'s own tab, does not end it', () {
      tour().start(Hint.firstNote);
      container.read(selectedShellTabProvider.notifier).select(ShellTab.synthesis);
      expect(tip(), Hint.firstNote);
    });

    test('a tab change with no tour on does nothing', () {
      container.read(tipsTourProvider);
      container.read(selectedShellTabProvider.notifier).select(ShellTab.capture);
      expect(tip(), isNull);
    });

    test('a tab change by hand after the tour moved on to another screen ends it only then', () {
      tour().start(Hint.appWasClosed);
      tour().next();
      expect(tip(), Hint.automaticSynthesis);
      container.read(selectedShellTabProvider.notifier).select(ShellTab.capture);
      expect(tip(), isNull);
    });

    test('is kept in memory only: a new container starts with no tour', () {
      tour().start(Hint.firstNote);
      final other = ProviderContainer();
      addTearDown(other.dispose);
      expect(other.read(tipsTourProvider), isNull);
    });
  });
}

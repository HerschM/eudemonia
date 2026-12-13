import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/features/hints/domain/hint.dart';
import 'package:eudaemonia/features/home/application/shell_state.dart';

/// The tab of the navigation shell that shows [screen].
ShellTab shellTabOf(HintScreen screen) => switch (screen) {
      HintScreen.capture => ShellTab.capture,
      HintScreen.synthesis => ShellTab.synthesis,
    };

/// The tip after [tip] on the tour, in the order the hints are offered; null after the last one.
Hint? tipAfter(Hint tip) {
  final next = Hint.values.indexOf(tip) + 1;
  return next < Hint.values.length ? Hint.values[next] : null;
}

/// The number of [tip] on the tour, from 1.
int tipNumber(Hint tip) => Hint.values.indexOf(tip) + 1;

/// How many tips the tour has: one for every hint.
int get tipCount => Hint.values.length;

/// The tour of the tips (TASK-157, user decision 2026-12-13): the tip it shows now, in its place on its
/// screen, or null when no tour is on. Started from the Tips screen in Settings, moved on by `Next`, ended by
/// `End tour`, by `Done` on the last tip, or by the user changing tabs by hand. Kept in memory only, never
/// stored; the tour changes no dismissed hint and none of the screens' `one hint per visit` flags.
class TipsTourNotifier extends Notifier<Hint?> {
  @override
  Hint? build() {
    // The user went to a tab that is not the tip's screen (a tap on the tab, a swipe): the tour is over. The
    // tour itself selects a tab only after it has set its tip, so its own moves never end it.
    ref.listen(selectedShellTabProvider, (_, tab) {
      final tip = state;
      if (tip != null && tab != null && tab != shellTabOf(tip.screen)) state = null;
    });
    return null;
  }

  /// Begins at [tip]: shows it and brings the tab of its screen to the front.
  void start(Hint tip) {
    // The tip first, then the tab: the other way round, the tab change would end the tour.
    state = tip;
    ref.read(selectedShellTabProvider.notifier).select(shellTabOf(tip.screen));
  }

  /// Moves on to the tip after the one shown; after the last one the tour ends. Nothing when no tour is on.
  void next() {
    final tip = state;
    if (tip == null) return;
    final after = tipAfter(tip);
    if (after == null) {
      end();
    } else {
      start(after);
    }
  }

  /// Ends the tour, wherever it is.
  void end() => state = null;
}

final tipsTourProvider = NotifierProvider<TipsTourNotifier, Hint?>(TipsTourNotifier.new);

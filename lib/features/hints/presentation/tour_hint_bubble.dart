import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/features/hints/application/tips_tour.dart';
import 'package:eudaemonia/features/hints/domain/hint.dart';
import 'package:eudaemonia/features/hints/presentation/hint_bubble.dart';
import 'package:eudaemonia/features/hints/presentation/hint_texts.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_settings.dart';

/// The bubble of [tip] as a screen shows it while the tour of the tips is on (TASK-157, user decision
/// 2026-12-13): only the tip's words (as the Tips screen reads them, with what they need of the screen:
/// [thoughtsInNote] of the note it sits at, whether the `Merge` chip is there, the settings of automatic
/// synthesis now), `Tip 3 of 10` at the left of the row of buttons, and `End tour` and `Next`, or `Done` on
/// the last tip. A tap on its body does nothing; it dismisses nothing and stores nothing (that is
/// `ConnectedHintBubble`'s, which this does not fold in). When it appears below the fold it scrolls itself
/// into view.
class TourHintBubble extends ConsumerStatefulWidget {
  final Hint tip;

  /// For [Hint.firstNote]: how many thoughts the note it sits at was written from.
  final int thoughtsInNote;

  /// For [Hint.editOptions]: whether the `Merge` chip is on the row of actions (two or more notes).
  final bool mergeChipShown;

  const TourHintBubble({super.key, required this.tip, this.thoughtsInNote = 2, this.mergeChipShown = true});

  /// The key of the bubble of [tip] on the tour.
  static Key keyOf(Hint tip) => Key('tour_hint_${tip.id}');

  static const Key nextKey = Key('tour_next');
  static const Key endKey = Key('tour_end');
  static const Key doneKey = Key('tour_done');

  @override
  ConsumerState<TourHintBubble> createState() => _TourHintBubbleState();
}

class _TourHintBubbleState extends ConsumerState<TourHintBubble> {
  @override
  void initState() {
    super.initState();
    _revealAfterFrame();
  }

  @override
  void didUpdateWidget(TourHintBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The next tip took this place: it is looked at again.
    if (oldWidget.tip != widget.tip) _revealAfterFrame();
  }

  /// Scrolls the list the bubble is in just far enough for all of it to be on screen; it never scrolls back up
  /// (the screen has already taken its list to the top, where every tip's place is).
  void _revealAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(Scrollable.ensureVisible(
        context,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      ));
    });
  }

  @override
  Widget build(BuildContext context) {
    final tip = widget.tip;
    final settings = tip == Hint.automaticSynthesis ? ref.watch(synthesisSettingsProvider) : null;
    final tour = ref.read(tipsTourProvider.notifier);
    final isLast = tipAfter(tip) == null;
    return HintBubble(
      key: TourHintBubble.keyOf(tip),
      text: hintText(
        tip,
        thoughtsInNote: widget.thoughtsInNote,
        mergeChipShown: widget.mergeChipShown,
        noteThreshold: settings?.noteThreshold ?? 3,
        inactivityMinutes: settings?.inactivityMinutes ?? 15,
      ),
      caption: tourCaption(tipNumber(tip), tipCount),
      buttons: isLast
          ? [HintButton(key: TourHintBubble.doneKey, label: tourDoneLabel, onPressed: (_) => tour.end())]
          : [
              HintButton(key: TourHintBubble.endKey, label: tourEndLabel, onPressed: (_) => tour.end()),
              HintButton(key: TourHintBubble.nextKey, label: tourNextLabel, onPressed: (_) => tour.next()),
            ],
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/core/platform/mail_composer.dart';
import 'package:eudaemonia/features/feedback/application/feedback_ask_store.dart';
import 'package:eudaemonia/features/feedback/application/feedback_draft.dart';
import 'package:eudaemonia/features/feedback/presentation/feedback_texts.dart';
import 'package:eudaemonia/features/hints/presentation/hint_bubble.dart';
import 'package:eudaemonia/features/hints/presentation/hint_texts.dart';
import 'package:eudaemonia/features/settings/presentation/send_feedback_link.dart';

/// The card that asks for feedback once, after the person has captured `feedbackAskAfterThoughts` thoughts
/// (TASK-161, user decision 2026-12-13): drawn like a one-time hint, under the newest thought of the first
/// screen, or at the top of the second (TASK-164, the user, 2026-12-14), with a field and two buttons. It is
/// not a hint: it teaches nothing, so it is not on the Tips screen and not in the tour.
///
/// `Send` opens the phone's mail app with a draft to the product's address that already holds what was
/// typed; the app sends nothing itself. Once a mail app took the draft the card is answered and gone; when
/// none did, a line says so and the card stays, with the typed words in its field. An empty field still
/// opens the draft: the person can write there. `Not now` answers the card without any draft. Answered, the
/// card never returns; the `Send feedback` link in Settings stays as it is. A tap on the card does nothing.
///
/// What is typed is kept in `feedbackDraftProvider`, not in the card: the card goes while a thought is being
/// recorded or transcribed and moves under a newer thought, and each card of each screen shows the same
/// words. A draft that a mail app took clears them; `Not now` leaves them, the card being gone for good.
///
/// In a list it asks to be kept when it is scrolled out of sight, so that what was typed is still there
/// when the person scrolls back (they may go and look at a thought while they write).
class FeedbackCard extends ConsumerStatefulWidget {
  const FeedbackCard({super.key});

  static const Key cardKey = Key('feedback_card');
  static const Key fieldKey = Key('feedback_card_field');
  static const Key sendKey = Key('feedback_card_send');
  static const Key notNowKey = Key('feedback_card_not_now');

  @override
  ConsumerState<FeedbackCard> createState() => _FeedbackCardState();
}

class _FeedbackCardState extends ConsumerState<FeedbackCard> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final answered = ref.read(feedbackAskAnsweredProvider.notifier);
    return HintBubble(
      key: FeedbackCard.cardKey,
      text: HintText.parse(feedbackAskText),
      field: HintField(
        key: FeedbackCard.fieldKey,
        hintText: feedbackFieldHint,
        maxLength: maxFeedbackLength,
        maxLines: feedbackFieldLines,
        controller: ref.read(feedbackDraftProvider),
      ),
      buttons: [
        HintButton(key: FeedbackCard.sendKey, label: feedbackSendLabel, onPressed: (_) => unawaited(_send())),
        HintButton(key: FeedbackCard.notNowKey, label: feedbackNotNowLabel, onPressed: (_) => answered.markAnswered()),
      ],
    );
  }

  /// A draft is being handed over: a second tap on `Send` meanwhile opens no second draft.
  bool _sending = false;

  Future<void> _send() async {
    if (_sending) return;
    _sending = true;
    // Everything the screen gives is taken before the wait: the mail app takes the phone's screen meanwhile.
    final messenger = ScaffoldMessenger.of(context);
    final composer = ref.read(mailComposerProvider);
    final answered = ref.read(feedbackAskAnsweredProvider.notifier);
    final draft = ref.read(feedbackDraftProvider);
    try {
      final opened = await composer.compose(
        to: SendFeedbackLink.address,
        subject: SendFeedbackLink.subject,
        body: draft.text.trim(),
      );
      if (opened) {
        answered.markAnswered();
        draft.clear();
      } else {
        messenger.showSnackBar(
          const SnackBar(behavior: SnackBarBehavior.floating, content: Text(SendFeedbackLink.couldNotOpenText)),
        );
      }
    } finally {
      _sending = false;
    }
  }
}

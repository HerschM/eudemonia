import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/core/platform/mail_composer.dart';
import 'package:eudaemonia/features/feedback/application/feedback_ask_store.dart';
import 'package:eudaemonia/features/feedback/presentation/feedback_texts.dart';
import 'package:eudaemonia/features/hints/presentation/hint_bubble.dart';
import 'package:eudaemonia/features/hints/presentation/hint_texts.dart';
import 'package:eudaemonia/features/settings/presentation/send_feedback_link.dart';

/// The card that asks for feedback once, after the person has captured `feedbackAskAfterThoughts` thoughts
/// (TASK-161, user decision 2026-12-13): drawn like a one-time hint, under the newest thought of the first
/// screen, with a field and two buttons. It is not a hint: it teaches nothing, so it is not on the Tips
/// screen and not in the tour.
///
/// `Send` opens the phone's mail app with a draft to the product's address that already holds what was
/// typed; the app sends nothing itself. Once a mail app took the draft the card is answered and gone; when
/// none did, a line says so and the card stays, with the typed words in its field. An empty field still
/// opens the draft: the person can write there. `Not now` answers the card without any draft. Answered, the
/// card never returns; the `Send feedback` link in Settings stays as it is. A tap on the card does nothing.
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
      field: const HintField(
        key: FeedbackCard.fieldKey,
        hintText: feedbackFieldHint,
        maxLength: maxFeedbackLength,
        maxLines: feedbackFieldLines,
      ),
      buttons: [
        HintButton(key: FeedbackCard.sendKey, label: feedbackSendLabel, onPressed: (typed) => unawaited(_send(typed))),
        HintButton(key: FeedbackCard.notNowKey, label: feedbackNotNowLabel, onPressed: (_) => answered.markAnswered()),
      ],
    );
  }

  Future<void> _send(String typed) async {
    // Everything the screen gives is taken before the wait: the mail app takes the phone's screen meanwhile.
    final messenger = ScaffoldMessenger.of(context);
    final composer = ref.read(mailComposerProvider);
    final answered = ref.read(feedbackAskAnsweredProvider.notifier);
    final opened = await composer.compose(
      to: SendFeedbackLink.address,
      subject: SendFeedbackLink.subject,
      body: typed.trim(),
    );
    if (opened) {
      answered.markAnswered();
    } else {
      messenger.showSnackBar(
        const SnackBar(behavior: SnackBarBehavior.floating, content: Text(SendFeedbackLink.couldNotOpenText)),
      );
    }
  }
}

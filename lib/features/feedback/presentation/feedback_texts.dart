// The words of the card that asks for feedback (TASK-161). The user's decision of 2026-12-13 (22:30, point 2)
// is the card itself: "Yes build the feedback card for this release only through hints and mail one. we can do
// the playstore one later." Every text below is the orchestrator's wording, put to the user on 2026-12-13.

/// What the card says (the orchestrator's wording, put to the user on 2026-12-13); marked the way
/// `HintText.parse` wants, with the name of a control between backticks.
const String feedbackAskText =
    'How is Eudae working for you? Tell us what to fix or add. `Send` opens your mail app with what you wrote.';

/// The hint of the field the person types in (the orchestrator's wording, put to the user on 2026-12-13).
const String feedbackFieldHint = 'What should be better?';

/// The button that opens the draft in the phone's mail app, with what was typed in it (the orchestrator's
/// wording, put to the user on 2026-12-13).
const String feedbackSendLabel = 'Send';

/// The button that closes the card for good (the orchestrator's wording, put to the user on 2026-12-13).
const String feedbackNotNowLabel = 'Not now';

/// The most that can be typed in the field (the orchestrator's number, put to the user on 2026-12-13).
const int maxFeedbackLength = 1000;

/// How many lines the field shows before it scrolls.
const int feedbackFieldLines = 4;

import 'package:eudaemonia/features/synthesis/application/thought_synthesis_state.dart';

// Round 8, decisions 2 and 4 (the user's review of 2026-12-12): a thought Synthesis could not write is
// shown as failed in Capture, and its card says what happened and offers to try again.

/// The label of the button on the card of a thought that could not be written.
const String synthesisRetryLabel = 'Try again';

/// The line under the text of a thought Synthesis could not write, for its stored failure [code]
/// ([synthesisFailureReply], [synthesisFailureStopped]); null for no code or any other reason.
String? describeSynthesisFailure(String? code) => switch (code) {
      synthesisFailureReply => "Could not be written into a note: the model's answer was not usable.",
      synthesisFailureStopped => 'Could not be written into a note: Synthesis stopped three times before it was done.',
      _ => null,
    };

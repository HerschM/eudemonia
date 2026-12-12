import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/notes/presentation/synthesis_failure_texts.dart';
import 'package:eudaemonia/features/synthesis/application/thought_synthesis_state.dart';

// Round 8, decision 4: a thought that could not be written is shown as failed, and its card says what happened.
void main() {
  test('a reply the model gave that could not be used says so', () {
    expect(
      describeSynthesisFailure(synthesisFailureReply),
      "Could not be written into a note: the model's answer was not usable.",
    );
  });

  test('a thought Synthesis stopped on says how often it was tried', () {
    expect(
      describeSynthesisFailure(synthesisFailureStopped),
      'Could not be written into a note: Synthesis stopped three times before it was done.',
    );
  });

  test('no code, an empty one or another reason gives no line', () {
    for (final code in <String?>[null, '', 'Model crashed.', 'synthesis:other', 'synthesis:', 'Synthesis:reply']) {
      expect(describeSynthesisFailure(code), isNull, reason: '$code');
    }
  });

  test('the button says Try again', () {
    expect(synthesisRetryLabel, 'Try again');
  });
}

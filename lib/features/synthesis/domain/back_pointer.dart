/// "the latter" and "the former" in a spoken thought (Round 8, decision 6; TASK-146).
///
/// A note reversed what "the latter" pointed to. The model tends to drop the "or not" of the
/// alternatives before such a phrase and then to replace the phrase by its own reading of it: in
/// the lab 33 of 98 invented sessions with one of the two phrases came out with the meaning lost or
/// turned round in the organised form. One sentence added to the request of the write turn keeps
/// the words. It is added only when a thought has one of the phrases, so every other session's
/// prompt is unchanged to the byte, and never to the system text, so kept readings stay valid.
library;

/// "the latter" or "the former", in any case. "the former owner" matches too: telling the two
/// uses apart needs more than a pattern, and the cost of the request is only a note closer to the
/// spoken words.
final RegExp backPointerPhrase = RegExp(r'\bthe (?:latter|former)\b', caseSensitive: false);

/// True when a thought points back with "the latter" or "the former".
bool hasBackPointer(List<String> thoughts) => thoughts.any(backPointerPhrase.hasMatch);

/// Added after the request of a write turn when a thought [hasBackPointer]. Measured in the lab on
/// 116 invented sessions and the six settings of the reported case: no meaning lost or turned round
/// with it, against 34 and 3 without. Its cost, for those sessions only: the note stays closer to
/// the spoken words (less mended, a task less often set apart).
const String backPointerRequest =
    'Some thoughts point back to something said before ("the latter", "the former", "the first one", '
    '"respectively", "the other way round", "either way"). Keep the sentence with the pointer and the '
    'sentence it points back to word for word.';

/// [request] as the user turn ends for [thoughts]: with [backPointerRequest] after it when a
/// thought points back, unchanged otherwise.
String withBackPointerRequest(String request, List<String> thoughts) =>
    hasBackPointer(thoughts) ? '$request $backPointerRequest' : request;

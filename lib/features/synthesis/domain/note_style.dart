/// The ways a session's note can be written (the style re-writer, FR5.3). Pure Dart. Each style is
/// data: its label and description for the picker, the system prompt of its write turn and the
/// rules a reply must meet. A reply that breaks its style's rules is invalid: nothing is written.
///
/// Every prompt ends with a worked example, because the model follows an example far better than
/// instructions; all but the journal's on the same invented thoughts. The organised prompt is the
/// one tuned on the user's sessions (lab comparison 2026-11-22); change it together with
/// tool/synthesis_prompt_lab/syn.py. The journal's is the fast lab's (`write_journal.json`).
library;

/// The style of a new session in a folder without another default, and of a stored session whose
/// style is unknown.
const String defaultNoteStyleId = 'organised';

/// The style id of a note the user edited by hand. Not one of [noteStyles]: it cannot be chosen,
/// has no prompt and is never rewritten automatically; new thoughts are appended under
/// [addedLaterHeading] (see [appendAddedLater]).
const String manualStyleId = 'manual';

const String manualStyleLabel = 'Edited by hand';

/// The heading above thoughts added to a note edited by hand.
const String addedLaterHeading = '**Added later**';

/// The style id of a note that is its thoughts exactly as captured (see [originalWordsNote]). Not
/// one of [noteStyles]: it has no prompt and never needs the model. It can be a folder's default
/// (see [isFolderDefaultStyle]).
const String originalWordsStyleId = 'original';

const String originalWordsLabel = 'Original words';

const String originalWordsDescription =
    'Your thoughts exactly as you said or wrote them, in order. Nothing is rewritten.';

/// The style id of a note the model could not write (Round 8, answer r8-01, 2026-12-12: "Keep it as a
/// note in your own words"): its thoughts exactly as captured under the model's own title, so that no
/// thought is left without a note. It is made like an Original words note ([originalWordsNote]) and
/// rebuilt from its thoughts at once whenever they change, so it never needs the model either. It
/// differs from Original words in what the user did and what comes next: the user did not choose it,
/// so it is never in a picker or a folder's list of styles, and it offers `Write again`; a thought
/// that joins it is written by the model, and a note so written takes the folder's default style.
const String ownWordsStyleId = 'own_words';

const String ownWordsLabel = 'In your own words';

/// The label shown for the style [id], including [manualStyleId], [originalWordsStyleId] and
/// [ownWordsStyleId].
String noteStyleLabel(String id) => switch (id) {
      manualStyleId => manualStyleLabel,
      originalWordsStyleId => originalWordsLabel,
      ownWordsStyleId => ownWordsLabel,
      _ => noteStyleById(id).label,
    };

/// Whether a note in style [id] is made from its thoughts without the language model
/// ([originalWordsStyleId] and [ownWordsStyleId]).
bool styleNeedsNoModel(String id) => id == originalWordsStyleId || id == ownWordsStyleId;

/// The one rule for a note whose style needs no language model: its text, made from
/// [currentNote] and its thoughts' [thoughtTexts] (in time order), or null when the style [id]
/// is written by the model. Every path that would otherwise flag a note for a rewrite, and the
/// write turn of a run, asks this first (TASK-113).
String? noteWithoutModel(String id, {required String currentNote, required List<String> thoughtTexts}) =>
    styleNeedsNoModel(id) ? originalWordsNote(currentNote, thoughtTexts) : null;

/// A note in [originalWordsStyleId]: the title line of [currentNote] (its first line, when that is
/// a heading), then every text of [thoughtTexts] as it was captured, separated by blank lines.
/// A note without a title line gets none, and a blank thought is left out. A first line that is
/// the first line of the first thought is that thought's own words, not a title: it is not put
/// above the thoughts a second time (a note made in a folder whose default is Original words has
/// no title, and a written thought may begin with a heading).
String originalWordsNote(String currentNote, List<String> thoughtTexts) {
  final texts = [
    for (final t in thoughtTexts)
      if (t.trim().isNotEmpty) t.trim(),
  ];
  final first = _firstLine(currentNote);
  final isTitle = first != null && _isHeading(first) && (texts.isEmpty || first != _firstLine(texts.first));
  return [if (isTitle) first, ...texts].join('\n\n');
}

String? _firstLine(String text) =>
    text.split(RegExp(r'\r\n|\r|\n')).map((l) => l.trim()).where((l) => l.isNotEmpty).firstOrNull;

/// [target] with [source] (a note merged into it) underneath after a blank line. The source's
/// title stays as it is and reads as a heading there; a source that is only a title gets it as
/// plain text, so no heading is left without anything under it.
String appendMergedNote(String target, String source) {
  final kept = target.trimRight();
  var added = source.trim();
  final title = added.split(RegExp(r'\r\n|\r|\n')).first.trim();
  if (_isHeading(title) && _withoutTitle(added).isEmpty) added = _headingWords(title);
  if (kept.trim().isEmpty) return added;
  if (added.isEmpty) return kept;
  return '$kept\n\n$added';
}

/// [note], edited by hand, with [fragment] (newly written thoughts) appended: under a new
/// [addedLaterHeading], or under the existing one when it is already the note's last heading. The
/// fragment's title is dropped, unless it is all there is.
String appendAddedLater(String note, String fragment) {
  final body = _withoutTitle(fragment);
  final added = body.isEmpty ? fragment.trim() : body;
  final kept = note.trimRight();
  if (kept.isEmpty) return '$addedLaterHeading\n\n$added';
  final lastHeading = kept.split(RegExp(r'\r\n|\r|\n')).map((l) => l.trim()).lastWhere(_isHeading, orElse: () => '');
  return lastHeading == addedLaterHeading ? '$kept\n\n$added' : '$kept\n\n$addedLaterHeading\n\n$added';
}

/// The whole body of an actionable note when the thoughts contain nothing to do.
const String noNextStepsSentence = 'No next steps were mentioned.';

/// Why a session cannot be written as a short summary: it is over one write turn and a summary
/// is never written in pieces.
const String tooLongForShortSummary = 'too long for a short summary';

class NoteStyleSpec {
  final String id;
  final String label;

  /// One line for the picker.
  final String description;

  /// The system text of the write turn, ending with its worked example.
  final String systemPrompt;

  /// The system text of a write turn for a part of a split thought, and of the one retry of a
  /// turn with a long thought (see `longThoughtWords`) whose plain reply left something out:
  /// [systemPrompt] with [longThoughtRules] after the every-thought rule. Null for a style that
  /// does not keep everything; it then uses [systemPrompt] for every turn.
  final String? longThoughtSystemPrompt;

  /// The last line of the user turn, after the numbered thoughts. Read last, so a style whose
  /// form the model tends to drift from repeats it here.
  final String request;

  /// Reply word bounds relative to the spoken words (the maximum gets 30 words of slack, the
  /// minimum applies from 30 spoken words). Null takes the model profile's value, which is what
  /// the fact-keeping styles use.
  final double? minOutputRatio;
  final double? maxOutputRatio;

  /// Whether every numbered thought must be found in the reply (`thoughtsMissingFrom`).
  final bool requiresEveryThought;

  /// Why a reply is not in this style's form, or null when it is.
  final String? Function(String note) formProblem;

  /// Whether a session too long for one write turn may be written in pieces and joined.
  final bool splittable;

  /// Whether a joined piece keeps its own title (it then reads as a section heading).
  final bool keepsPieceTitles;

  /// The single body line that stands for "nothing in this style", dropped when another piece
  /// has content.
  final String? emptyBody;

  /// The length guard of a style that tends to add what was not said (the journal): a reply that
  /// has passed every check but is longer than [tooLongRatio] times the spoken words plus
  /// [tooLongSlackWords] (see [isTooLong]) is asked for once more with [strictRequest] as the last
  /// line of the user turn; the shorter valid reply is kept. Null for a style without the guard.
  final String? strictRequest;
  final double? tooLongRatio;
  final int tooLongSlackWords;

  /// The second try of a style whose reply can still hold a spoken correction ("..., no, ...", see
  /// `hasSlip`): a valid reply that holds one, and is not too long, is asked for once more with this
  /// as the last line of the user turn; the second reply is kept when it is valid, not too long and
  /// clean. Only one second try is made per turn: the length guard goes first. Null for a style
  /// without it.
  final String? slipStrictRequest;

  /// True for a style whose write turns add `backPointerRequest` when a thought says "the latter" or
  /// "the former" (see `back_pointer.dart`). Set where it was measured: the Journal style, whose
  /// strict second try dropped both "or not" before "the latter" in the real pipeline (the organised
  /// form adds it in `buildChecklistWritePrompt`). Not set for styles nothing was measured for.
  final bool keepsBackPointers;

  const NoteStyleSpec({
    required this.id,
    required this.label,
    required this.description,
    required this.systemPrompt,
    this.longThoughtSystemPrompt,
    required this.requiresEveryThought,
    required this.formProblem,
    this.request = 'Write the note.',
    this.minOutputRatio,
    this.maxOutputRatio,
    this.splittable = true,
    this.keepsPieceTitles = false,
    this.emptyBody,
    this.strictRequest,
    this.tooLongRatio,
    this.tooLongSlackWords = 0,
    this.slipStrictRequest,
    this.keepsBackPointers = false,
  });

  /// The system text of a write turn: the long-thought text when it is asked for and this style
  /// has one, otherwise [systemPrompt].
  String systemPromptFor({required bool longThought}) =>
      longThought ? longThoughtSystemPrompt ?? systemPrompt : systemPrompt;

  /// Whether [note], a valid reply to [thoughts], is longer than the thoughts allow: the words of
  /// the note without its first line (the title) are more than [tooLongRatio] times the words of
  /// the thoughts plus [tooLongSlackWords]. Always false for a style without the length guard.
  bool isTooLong(String note, List<String> thoughts) {
    final ratio = tooLongRatio;
    if (ratio == null) return false;
    final body = _wordCount(note.trim().split('\n').skip(1).join(' '));
    final spoken = thoughts.fold<int>(0, (n, t) => n + _wordCount(t));
    return body > ratio * spoken + tooLongSlackWords;
  }

  /// [first] and [second], two pieces written in this style, as one note: one title, and for the
  /// actionable style at most one no-steps line. Organised and professional pieces are kept as
  /// written; a later piece's title then reads as a heading.
  String join(String first, String second) {
    if (keepsPieceTitles) return '$first\n\n$second';
    final lines = [...first.split('\n'), '', ..._withoutTitle(second).split('\n')];
    final empty = emptyBody;
    if (empty != null) {
      final hasContent = _bodyLines(lines.join('\n')).any((l) => l != empty && !_isHeading(l));
      var keptEmpty = false;
      lines.removeWhere((l) {
        if (l.trim() != empty) return false;
        if (hasContent || keptEmpty) return true;
        keptEmpty = true;
        return false;
      });
    }
    return lines.join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  }
}

/// The style [id] names; an unknown id (an old or damaged value) reads as organised.
NoteStyleSpec noteStyleById(String id) => noteStyles.firstWhere((s) => s.id == id, orElse: () => noteStyles.first);

/// Whether [id] is a style with a prompt (one of [noteStyles]; not [manualStyleId],
/// [originalWordsStyleId] or [ownWordsStyleId]).
bool isKnownNoteStyle(String id) => noteStyles.any((s) => s.id == id);

/// Whether [id] can be a folder's default style: one of [noteStyles] or [originalWordsStyleId],
/// never [manualStyleId] or [ownWordsStyleId].
bool isFolderDefaultStyle(String id) => id == originalWordsStyleId || isKnownNoteStyle(id);

/// The ids of the styles the pickers offer, in picker order (user decision 2026-12-07, `styles`:
/// "yes the styles you mentioned at launch are fine. we can hide the rest of them"; and 2026-12-09,
/// `style-actionable`: Actionable next steps leaves the pickers, "then let's skip it"). The others
/// are hidden until they are verified; they stay in [noteStyles], so a note or folder that already
/// uses one keeps it and it keeps working.
const List<String> offeredNoteStyleIds = ['organised', 'journal'];

/// The styles of [noteStyles] the pickers offer ([offeredNoteStyleIds]), in picker order.
final List<NoteStyleSpec> offeredNoteStyles = [for (final id in offeredNoteStyleIds) noteStyleById(id)];

/// The styles a picker lists for a note or folder whose style is [currentId]: [offeredNoteStyles],
/// then [currentId]'s own style as an extra when it is a style with a prompt that is not offered, so
/// the user sees what is set and can keep it. [originalWordsStyleId] is the picker's own last row;
/// [manualStyleId] and [ownWordsStyleId] are not choices; none of them is added.
List<NoteStyleSpec> pickerNoteStyles(String currentId) => [
      ...offeredNoteStyles,
      if (isKnownNoteStyle(currentId) && !offeredNoteStyleIds.contains(currentId)) noteStyleById(currentId),
    ];

/// Every style with a prompt, in table order (the first is [defaultNoteStyleId]): the styles that
/// are valid ids, whether or not the pickers offer them (see [offeredNoteStyles]).
const List<NoteStyleSpec> noteStyles = [
  NoteStyleSpec(
    id: 'organised',
    label: 'Organised',
    description: 'A title, an opening line, points and a checklist of what is still to do, with every detail kept.',
    systemPrompt: _organisedSystem,
    longThoughtSystemPrompt: _organisedLongSystem,
    requiresEveryThought: true,
    formProblem: _anyForm,
    keepsPieceTitles: true,
  ),
  NoteStyleSpec(
    id: 'concise',
    label: 'Short summary',
    description: 'A title and one to three sentences with the core of what you said.',
    systemPrompt: _conciseSystem,
    request: 'Write the note: the title, then at most three short sentences with only what was said.',
    requiresEveryThought: false,
    formProblem: _summaryProblem,
    minOutputRatio: 0,
    maxOutputRatio: 0.5,
    splittable: false,
  ),
  NoteStyleSpec(
    id: 'bullets',
    label: 'Key points',
    description: 'A title and one flat list of bullet points, with every detail kept.',
    systemPrompt: _bulletsSystem,
    longThoughtSystemPrompt: _bulletsLongSystem,
    requiresEveryThought: true,
    formProblem: _keyPointsProblem,
  ),
  NoteStyleSpec(
    id: 'professional',
    label: 'Professional',
    description: 'The organised note in polished, neutral business wording.',
    systemPrompt: _professionalSystem,
    longThoughtSystemPrompt: _professionalLongSystem,
    requiresEveryThought: true,
    formProblem: _anyForm,
    keepsPieceTitles: true,
  ),
  NoteStyleSpec(
    id: 'journal',
    label: 'Journal entry',
    description: 'A title and paragraphs in your own voice, keeping feelings and reasons.',
    systemPrompt: _journalSystem,
    request: 'Write the diary entry.',
    requiresEveryThought: true,
    formProblem: _proseProblem,
    // A second, strict try for an entry longer than the thoughts allow: in the judged sample the
    // limit caught 8 of 10 additions and no clean entry (`write_journal.json`).
    strictRequest: 'Write the diary entry. Use only what was said and add nothing: the entry must not be longer than the thoughts.',
    tooLongRatio: 1.2,
    tooLongSlackWords: 5,
    // A second, strict try for an entry that still holds a spoken correction (`write_journal.json`).
    slipStrictRequest:
        'Write the diary entry. The speaker corrected themselves while talking ("..., no, ..." or "sorry, ..."): write only the corrected version, and leave out the slip and the words "no", "sorry" and "I mean" that went with it.',
    keepsBackPointers: true,
  ),
  NoteStyleSpec(
    id: 'actionable',
    label: 'Actionable next steps',
    description: 'A checklist of the things to do, each starting with a verb.',
    systemPrompt: _actionableSystem,
    request: 'Write the next steps: only what the speaker still has to do.',
    requiresEveryThought: false,
    formProblem: _stepsProblem,
    minOutputRatio: 0,
    emptyBody: noNextStepsSentence,
  ),
  NoteStyleSpec(
    id: 'casual',
    label: 'Casual note',
    description: 'A friendly, natural note, as you would write it to yourself.',
    systemPrompt: _casualSystem,
    longThoughtSystemPrompt: _casualLongSystem,
    request: 'Write the casual note in your own words, without the filler of speech such as "so yeah" or "like".',
    requiresEveryThought: true,
    formProblem: _proseProblem,
  ),
];

// ---- reply form ----

final RegExp _taskLine = RegExp(r'^[-*]\s+\[[ xX]\]\s+\S');
final RegExp _bulletLine = RegExp(r'^[-*•]\s+\S');
final RegExp _headingLine = RegExp(r'^(\*\*[^*]+\*\*:?|#{1,6}\s+.+)$');
final RegExp _sentenceEnd = RegExp(r'[.!?]+(?=\s|$)');

bool _isTask(String line) => _taskLine.hasMatch(line);
bool _isBullet(String line) => !_isTask(line) && _bulletLine.hasMatch(line);
bool _isHeading(String line) => _headingLine.hasMatch(line);

/// The words of heading [line] without its `**` or `#` markers (a trailing colon is kept).
String _headingWords(String line) => line.replaceFirst(RegExp(r'^#{1,6}\s+'), '').replaceAll('**', '').trim();

/// The note's non-blank lines, trimmed, after its title (a first line that is a heading).
List<String> _bodyLines(String note) {
  final lines = [
    for (final l in note.split(RegExp(r'\r\n|\r|\n')))
      if (l.trim().isNotEmpty) l.trim(),
  ];
  if (lines.isNotEmpty && _isHeading(lines.first)) lines.removeAt(0);
  return lines;
}

/// [piece] without its first line when that line is a heading (its title).
String _withoutTitle(String piece) {
  final lines = piece.split('\n');
  final first = lines.indexWhere((l) => l.trim().isNotEmpty);
  if (first >= 0 && _isHeading(lines[first].trim())) lines.removeAt(first);
  return lines.join('\n').trim();
}

int _wordCount(String text) => text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;

String? _anyForm(String note) => null;

String? _summaryProblem(String note) {
  final body = _bodyLines(note);
  if (body.isEmpty) return 'no summary under the title';
  if (body.any((l) => _isTask(l) || _isBullet(l))) return 'a list instead of sentences';
  if (body.any(_isHeading)) return 'a heading under the title';
  final text = body.join(' ');
  var sentences = _sentenceEnd.allMatches(text).length;
  if (!RegExp(r'[.!?]$').hasMatch(text)) sentences++;
  return sentences > 3 ? '$sentences sentences' : null;
}

String? _keyPointsProblem(String note) {
  final body = _bodyLines(note);
  if (body.any(_isTask)) return 'tasks instead of bullet points';
  if (body.any(_isHeading)) return 'a heading under the title';
  return body.any(_isBullet) ? null : 'no bullet points';
}

String? _proseProblem(String note) {
  final body = _bodyLines(note);
  if (body.isEmpty) return 'no text under the title';
  return body.any((l) => _isTask(l) || _isBullet(l)) ? 'bullet points instead of paragraphs' : null;
}

String? _stepsProblem(String note) {
  final body = _bodyLines(note);
  if (body.length == 1 && body.single == noNextStepsSentence) return null;
  if (body.any(_isBullet)) return 'plain bullet points instead of tasks';
  if (!body.any(_isTask)) return 'no tasks';
  if (body.any((l) => !_isTask(l) && !_isHeading(l))) return 'text that is not a task';
  return null;
}

// ---- prompts ----

const String _intro = 'The thoughts were dictated by one person, in order, and transcribed by speech recognition.\n';

const String _exampleThoughts = 'Example:\n'
    'Thoughts:\n'
    '1. Remind me to email Daniel the contract before Friday.\n'
    '2. Okay so, um, I went to see the flat on Park Street yesterday and honestly I liked it a lot, it has two bedrooms and the rent is eighteen hundred a month, which is, like, two hundred more than what we pay now. The landlord said we need to decide by the tenth. I already sent him our documents this morning. Sam still wants to see it, so we will go together on Sunday. I am a bit worried about the noise from the main road though. So yeah, that is where things are.\n'
    'Note:\n';

const String _keepFacts =
    '- Keep every fact: names, numbers, dates, times, places, items in lists, reasons, decisions, plans, purchases, feelings.\n';
const String _keepTense = '- Keep what has already happened, what is planned and what is only wished as the speaker said it.\n';
const String _leaveOut = '- Leave out filler, repetition, false starts and remarks about the recording itself.\n';
const String _corrections = '- When the speaker corrects themselves, keep only the corrected version.\n';
const String _everyThought =
    '- Every numbered thought must appear in the note. Go through them in order and leave none out, including what the speaker says at the very end.\n';

/// The rules of the long-thought text (see [NoteStyleSpec.longThoughtSystemPrompt]), after the
/// every-thought rule: a long thought (a story, something read aloud) must not be written as its
/// opening sentence alone, nor forced into the speaker's first person. Never the first try for an
/// unsplit thought: on ordinary sessions they made Qwen3-4B keep long thoughts nearly verbatim, in
/// fewer headings and longer bullets (TASK-104).
const String longThoughtRules =
    '- A thought can be long: a story, a description or something read aloud. Its opening words do not stand for the rest: write all of it into the note, in the order it was told. What is read aloud or dictated is never a remark about the recording.\n'
    '- A story, a description or a quote keeps its own point of view: "Maya opened the door" stays about Maya. Only what the speaker says about themselves is written in the first person.\n';

const String _organisedSystem = '$_organisedHead$_organisedTail';
const String _organisedLongSystem = '$_organisedHead$longThoughtRules$_organisedTail';

const String _organisedHead =
    'You turn spoken thoughts into one organised written note. $_intro'
    '\n'
    'Write the note like this:\n'
    '- First line: a title of at most six words.\n'
    '- Then bullet points, each starting with "- ". When there is more than one topic, put a short heading above each group.\n'
    '- Each bullet is one short, complete sentence in the first person, as the speaker.\n'
    '\n'
    'Rules:\n'
    '$_keepFacts'
    '$_keepTense'
    '$_leaveOut'
    '$_corrections'
    '$_everyThought';
const String _organisedTail =
    '- Add nothing that was not said. No advice, no summary sentence at the end.\n'
    '- Output only the note.\n'
    '\n'
    '$_exampleThoughts'
    '**Contract and Park Street Flat**\n'
    '\n'
    '**Tasks**\n'
    '- I need to email Daniel the contract before Friday.\n'
    '\n'
    '**Flat**\n'
    '- I saw the flat on Park Street yesterday and liked it a lot.\n'
    '- It has two bedrooms and the rent is 1,800 a month, 200 more than we pay now.\n'
    '- The landlord needs our decision by the 10th.\n'
    '- I already sent him our documents this morning.\n'
    '- Sam and I will see it together on Sunday.\n'
    '- I am a bit worried about the noise from the main road.';

const String _conciseSystem =
    'You turn spoken thoughts into one short summary note. $_intro'
    '\n'
    'Write the note like this:\n'
    '- First line: a title of at most six words.\n'
    '- Then one to three short sentences, at most 60 words in all, in the first person, as the speaker.\n'
    '- No bullet points and no headings.\n'
    '\n'
    'Rules:\n'
    '- This is a summary: keep only the main points and the most important names, numbers, dates and decisions. Leave out the smaller details.\n'
    '$_keepTense'
    '$_leaveOut'
    '$_corrections'
    '- Add nothing that was not said. No advice. When little was said, the summary is just as short.\n'
    '- Output only the note.\n'
    '\n'
    '$_exampleThoughts'
    '**Contract and Park Street Flat**\n'
    '\n'
    'I need to email Daniel the contract before Friday. I liked the two-bedroom flat on Park Street at 1,800 a month, '
    'I already sent our documents, and Sam and I will see it on Sunday before we decide by the 10th.';

const String _bulletsSystem = '$_bulletsHead$_bulletsTail';
const String _bulletsLongSystem = '$_bulletsHead$longThoughtRules$_bulletsTail';

const String _bulletsHead =
    'You turn spoken thoughts into one note of key points. $_intro'
    '\n'
    'Write the note like this:\n'
    '- First line: a title of at most six words.\n'
    '- Then one flat list of bullet points, each starting with "- ". No headings and no sub-points.\n'
    '- Each bullet is one short, complete sentence in the first person, as the speaker.\n'
    '\n'
    'Rules:\n'
    '$_keepFacts'
    '$_keepTense'
    '$_leaveOut'
    '$_corrections'
    '$_everyThought';
const String _bulletsTail =
    '- Add nothing that was not said. No advice, no summary sentence at the end.\n'
    '- Output only the note.\n'
    '\n'
    '$_exampleThoughts'
    '**Contract and Park Street Flat**\n'
    '\n'
    '- I need to email Daniel the contract before Friday.\n'
    '- I saw the flat on Park Street yesterday and liked it a lot.\n'
    '- It has two bedrooms and the rent is 1,800 a month, 200 more than we pay now.\n'
    '- The landlord needs our decision by the 10th.\n'
    '- I already sent him our documents this morning.\n'
    '- Sam and I will see it together on Sunday.\n'
    '- I am a bit worried about the noise from the main road.';

const String _professionalSystem = '$_professionalHead$_professionalTail';
const String _professionalLongSystem = '$_professionalHead$longThoughtRules$_professionalTail';

const String _professionalHead =
    'You turn spoken thoughts into one organised note in professional wording. $_intro'
    '\n'
    'Write the note like this:\n'
    '- First line: a title of at most six words.\n'
    '- Then bullet points, each starting with "- ". When there is more than one topic, put a short heading above each group.\n'
    '- Each bullet is one complete sentence in polished, neutral business wording, in the first person, as the speaker.\n'
    '\n'
    'Rules:\n'
    '$_keepFacts'
    '- Do not make anything sound more certain, more urgent or more formal an agreement than the speaker said.\n'
    '$_keepTense'
    '$_leaveOut'
    '$_corrections'
    '$_everyThought';
const String _professionalTail =
    '- Add nothing that was not said. No advice, no summary sentence at the end.\n'
    '- Output only the note.\n'
    '\n'
    '$_exampleThoughts'
    '**Contract and Park Street Flat**\n'
    '\n'
    '**Tasks**\n'
    '- I need to send Daniel the contract before Friday.\n'
    '\n'
    '**Flat**\n'
    '- I viewed the Park Street flat yesterday and was very positive about it.\n'
    '- It has two bedrooms; the rent is 1,800 per month, 200 above our current rent.\n'
    '- The landlord requires our decision by the 10th.\n'
    '- I submitted our documents to him this morning.\n'
    '- Sam and I will view it together on Sunday.\n'
    '- My one concern is noise from the main road.';

/// The system text of the journal style: written for diary entries and shared with the fast lab
/// (`tool/synthesis_lab/prompts/write_journal.json`, a test compares them; change both together).
/// It has no separate long-thought text: a long thought and a part of a split thought are written
/// with it too.
const String _journalSystem =
    'You turn the spoken thoughts of one person into one diary entry. All the thoughts are about the same matter. They were dictated in order and transcribed by speech recognition.\n'
    '\n'
    'The first line is a title of at most seven words that names what the entry is about (never the first words that were said, never a remark about the recording). Then comes the entry in paragraphs, in the speaker\'s own voice ("I"), without headings, without bullet points and without lists. Everything that was said is in the entry, in the order it was said, but written the way the person would write it down afterwards: correct sentences, no filler, nothing said twice. Start a new paragraph where the telling moves on; a paragraph has at most five sentences.\n'
    '\n'
    'Rules:\n'
    '- Nothing that was said may be missing: every name, number, date, day, time, place, price, reason, decision, plan, feeling and opinion, including what is said at the very end. Never sum up several sentences in one, and never leave out a feeling because it is repeated in other words.\n'
    '- Write correct, natural English in full sentences, whatever the grammar of the speech: mend every broken, shortened or wrongly ordered sentence ("since morning head is paining" becomes "My head has been aching since the morning"). Keep the speaker\'s tone and their own words for feelings; do not explain, soften, judge or guess what the speaker left unsaid.\n'
    '- A thing the speaker still wants to do stays a sentence of the entry, with the meaning it had.\n'
    '- When the speaker corrects something ("three, no, four years"), also in a later sentence or thought ("Sorry, October was 1,100, not 900"), write the corrected value where the old one stood and leave the old value and the correcting remark out.\n'
    '- Write amounts, quantities, ages, dates and clock times in figures. Never change the value.\n'
    '- Speech recognition sometimes writes a name or an unusual word wrongly, so a word can look odd or out of place. Keep such a word exactly as it stands. Never swap it for a similar word and never leave it out.\n'
    '- Leave out filler ("um", "anyway", "you know"), false starts, words said twice for emphasis or by mistake, and every remark about the recording or about an interruption ("is this still going?", "hang on, that is the dryer").\n'
    '- Add nothing that was not said: no reason, no feeling, no conclusion, no advice, no closing sentence of your own. When the speech breaks off in the middle of a sentence, leave that broken piece out; never finish it and never guess what was meant. When you are not sure what a sentence means, keep its words.\n'
    '- Output only the entry.\n'
    '\n'
    'Example:\n'
    'Thoughts:\n'
    '1. So, um, the review with Priya was today and I keep going over it. She said the report was fine but that I go quiet in meetings and, I don\'t know, that stung, because I thought I\'d been doing better. I didn\'t say anything back, I just nodded.\n'
    '2. On the way home I nearly rang my sister and then didn\'t. I think what bothers me is that she\'s right, Priya I mean. Two years I am there now, no, three, and still I wait for someone to ask me.\n'
    'Note:\n'
    '**Review with Priya**\n'
    '\n'
    'The review with Priya was today and I keep going over it. She said the report was fine but that I go quiet in meetings. That stung, because I thought I had been doing better. I did not say anything back, I just nodded.\n'
    '\n'
    'On the way home I nearly rang my sister and then did not. I think what bothers me is that Priya is right. I have been there for 3 years now, and I still wait for someone to ask me.\n'
    '\n'
    'Example:\n'
    'Thoughts:\n'
    '1. Today I am feeling very low only. Since morning head is paining and I not slept properly, two nights now. Is this still recording? Okay.\n'
    '2. Amma called, she is asking when I come home, I told Diwali, no, after Diwali, the tickets are too costly before. I am missing home food very much, very much. Tonight call Ravi also.\n'
    'Note:\n'
    '**Feeling low and missing home**\n'
    '\n'
    'I am feeling very low today. My head has been aching since the morning and I have not slept properly for 2 nights.\n'
    '\n'
    'Amma called and asked when I am coming home. I told her after Diwali, because the tickets are too costly before. I miss home food very much. I need to call Ravi tonight as well.';


const String _actionableSystem =
    'You turn spoken thoughts into one list of next steps. $_intro'
    '\n'
    'Write the note like this:\n'
    '- First line: a title of at most six words.\n'
    '- Then one line for each thing the speaker has to do, each starting with "- [ ] ".\n'
    '- Each step starts with a verb and keeps who, what, when and how many, as the speaker said them.\n'
    '- When the thoughts contain nothing to do, write the title and then only this line: $noNextStepsSentence\n'
    '\n'
    'Rules:\n'
    '- Only things the speaker still has to do become steps. Leave out everything else: descriptions, opinions, feelings, observations and test results.\n'
    '- Something already done is not a step: "I already bought the shoes" is left out.\n'
    '- A meeting, appointment or deadline the speaker has is a step, with its day and time.\n'
    '- Keep the meaning of each step exactly as said: "fix the screen that freezes" stays "Fix the screen that freezes."\n'
    '$_keepTense'
    '$_leaveOut'
    '$_corrections'
    '- Add nothing that was not said. No advice and no steps the speaker did not mention.\n'
    '- Do not number the steps and do not use plain "- " bullets.\n'
    '- Output only the note.\n'
    '\n'
    '$_exampleThoughts'
    '**Contract and Park Street Flat**\n'
    '\n'
    '- [ ] Email Daniel the contract before Friday.\n'
    '- [ ] See the Park Street flat with Sam on Sunday.\n'
    '- [ ] Give the landlord our decision on the flat by the 10th.';

const String _casualSystem = '$_casualHead$_casualTail';
const String _casualLongSystem = '$_casualHead$longThoughtRules$_casualTail';

const String _casualHead =
    'You turn spoken thoughts into one casual note. $_intro'
    '\n'
    'Write the note like this:\n'
    '- First line: a title of at most six words.\n'
    '- Then a friendly, natural note in short paragraphs, as the speaker would write it to themselves, in the first person.\n'
    '- No bullet points, no lists and no headings.\n'
    '\n'
    'Rules:\n'
    '$_keepFacts'
    '$_keepTense'
    '$_leaveOut'
    '$_corrections'
    '$_everyThought';
const String _casualTail =
    '- Add nothing that was not said. No advice, no summary sentence at the end.\n'
    '- Output only the note.\n'
    '\n'
    '$_exampleThoughts'
    '**Contract and Park Street Flat**\n'
    '\n'
    'Email Daniel the contract before Friday!\n'
    '\n'
    'Saw the Park Street flat yesterday and honestly really liked it. Two bedrooms, 1,800 a month, so 200 more than we '
    'pay now. The landlord wants our decision by the 10th, and I already sent him our documents this morning. Sam '
    "still wants to see it, so we're going together on Sunday. My one worry is the noise from the main road.";

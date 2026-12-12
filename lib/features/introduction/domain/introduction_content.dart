/// Which drawing sits above a step's text.
enum IntroductionStepKind { brief, speak, write, synthesis, private }

/// One step of the introduction: a small label, a title, a sentence or two, and the drawing to show.
class IntroductionStep {
  /// Stored in normal case; drawn in upper case. `null` for a step that carries no label (the first
  /// one, user decision 2026-12-03).
  final String? eyebrow;
  final String title;
  final String body;
  final IntroductionStepKind kind;

  const IntroductionStep({this.eyebrow, required this.title, required this.body, required this.kind});
}

/// Every word of the first-run introduction (user decision 2026-12-02, TASK-131).
abstract final class IntroductionContent {
  static const splashName = 'Eudae';
  static const splashTagline = 'Think out loud. Get organised notes.';
  static const beginLabel = 'Begin';
  static const skipLabel = 'Skip';
  static const nextTooltip = 'Next';
  static const finishFirstRunLabel = 'Set up Eudae';
  static const finishReplayLabel = 'Done';
  static const androidNote = 'Android will ask for the microphone and notifications next.';

  static const steps = <IntroductionStep>[
    IntroductionStep(
      title: "Good ideas don't wait",
      body:
          'They arrive mid-walk, mid-task, mid-sentence. Eudae catches them in a second and turns them '
          'into notes you can use.',
      kind: IntroductionStepKind.brief,
    ),
    IntroductionStep(
      eyebrow: 'Speak',
      title: 'One tap. Just talk.',
      body:
          'Hit the mic in your notifications or on your home screen, without even opening the app.',
      kind: IntroductionStepKind.speak,
    ),
    IntroductionStep(
      eyebrow: 'Write',
      title: "Can't talk? Type.",
      body:
          'In a meeting, on a train, somewhere quiet. Tap the pen and your thought lands right beside the '
          'spoken ones.',
      kind: IntroductionStepKind.write,
    ),
    IntroductionStep(
      eyebrow: 'Synthesis',
      title: 'From scattered to sorted',
      body:
          'Eudae groups thoughts about the same thing into a single note, files it in the right folder and '
          'writes it up cleanly. Your own words are never lost.',
      kind: IntroductionStepKind.synthesis,
    ),
    IntroductionStep(
      eyebrow: 'Private',
      title: 'Your mind stays yours',
      body:
          'No account. No sign-up. The AI runs on your phone, so nothing you say leaves the phone unless you '
          'choose to back it up. One model download and you are ready.',
      kind: IntroductionStepKind.private,
    ),
  ];
}

/// One thought of the Synthesis step's example: said aloud or typed, and its words.
class IntroductionExampleThought {
  final bool written;
  final String text;

  const IntroductionExampleThought({required this.written, required this.text});
}

/// The example the Synthesis step shows (user request 2026-12-12, TASK-156): three thoughts, then the
/// note Eudae wrote from them. It is a real output: the app's own writing pipeline, with the shipped
/// Qwen3 4B profile, wrote this note from these three thoughts on 2026-12-12. Not a word of it is
/// changed, and none of it is a person's data.
abstract final class IntroductionExample {
  static const thoughts = <IntroductionExampleThought>[
    IntroductionExampleThought(written: false, text: "Mom's birthday is on the fourteenth."),
    IntroductionExampleThought(written: true, text: 'Book a table at that Italian place she likes'),
    IntroductionExampleThought(written: false, text: 'And order a cake. Chocolate, no nuts.'),
  ];

  static const folder = 'Personal';
  static const noteTitle = "Mom's birthday";
  static const noteText = "Mom's birthday is on the 14th.";
  static const noteHeading = 'To do';
  static const noteTasks = <String>['Book a table at the Italian place she likes.', 'Order a chocolate cake, no nuts.'];

  /// What a note card of the app says for three thoughts (`describeNoteOrigin(3)`; a test keeps the two
  /// equal, since this feature does not import another feature's screens).
  static const noteOrigin = 'From 3 thoughts';

  /// The one label a screen reader reads for the drawing, built from the words above.
  static String get semanticsLabel {
    assert(thoughts.length == 3, 'The label says "Three thoughts".');
    return 'Example. Three thoughts: ${thoughts.map((t) => _sentence(t.text)).join(' ')} '
        "Eudae's note, in the folder $folder: ${_sentence(noteTitle)} ${_sentence(noteText)} "
        '$noteHeading: ${noteTasks.map(_sentence).join(' ')}';
  }

  /// [text] as a sentence of its own: it ends with a full stop unless it already ends a sentence.
  static String _sentence(String text) => RegExp(r'[.!?]$').hasMatch(text) ? text : '$text.';
}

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

  /// The optional line about what the person does, on the Synthesis step of a first run (user
  /// decision 2026-12-09, `fold-start`, FR11.41): it goes into the description of the Work folder.
  static const workFieldCaption = 'What do you do? (optional)';
  static const workFieldHint = 'e.g. I run a small catering business';
  static const workFieldNote =
      'One line helps Eudae tell your work from the rest. You can change it later in Settings.';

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

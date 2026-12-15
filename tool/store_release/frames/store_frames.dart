/// The set of store pictures as data: colours, measures and the eight frames
/// (plus the spare). Nothing here draws or reads a file.
///
/// The words, scenes and backgrounds follow `STORE_PICTURE_PRINCIPLES.md`
/// Section 6, the colours Section 5.B and the measures Section 5.A. The
/// headlines and the rules of that file bind this one: when they disagree,
/// this one is corrected (or the document is, on the user's decision). Its
/// Section 5 describes the measures here and follows them when they change.
library;

/// The colours of the frames (0xAARRGGBB). All but [goldBackground] and
/// [phoneBezel] are the tokens of Section 5.B.
class FrameColors {
  const FrameColors._();

  /// The app's accent (`AppColors.accentCapture`): the key word and the thread
  /// on ink, and the hairline round an enlarged element on ink.
  static const int gold = 0xFFE5C98A;

  /// The gold of the first and the last picture: the accent, deepened because
  /// the accent itself reads too pale next to the cream pictures at store size.
  static const int goldBackground = 0xFFDDB45F;

  /// Background of the dark pictures; the headline on gold and cream.
  static const int ink = 0xFF14110E;

  /// Background of the light pictures; the headline on ink.
  static const int cream = 0xFFF5EDDF;

  /// The key word on cream, the thread on cream.
  static const int deepGold = 0xFFA87A22;

  /// The plain outline of the phone: darker than ink, so that it shows on ink.
  static const int phoneBezel = 0xFF0B0A08;
}

/// The three backgrounds of Section 5.B.
enum FrameBackground {
  gold(
    background: FrameColors.goldBackground,
    headline: FrameColors.ink,
    keyWord: FrameColors.ink,
    thread: FrameColors.ink,
    threadOpacity: 0.55,
    border: FrameColors.deepGold,
    shadowOpacity: 0.30,
    rim: false,
  ),
  ink(
    background: FrameColors.ink,
    headline: FrameColors.cream,
    keyWord: FrameColors.gold,
    thread: FrameColors.gold,
    threadOpacity: 0.85,
    border: FrameColors.gold,
    shadowOpacity: 0.55,
    rim: true,
  ),
  cream(
    background: FrameColors.cream,
    headline: FrameColors.ink,
    keyWord: FrameColors.deepGold,
    thread: FrameColors.deepGold,
    threadOpacity: 0.90,
    border: FrameColors.deepGold,
    shadowOpacity: 0.24,
    rim: false,
  );

  const FrameBackground({
    required this.background,
    required this.headline,
    required this.keyWord,
    required this.thread,
    required this.threadOpacity,
    required this.border,
    required this.shadowOpacity,
    required this.rim,
  });

  /// The fill of the picture.
  final int background;

  /// Colour of the plain words of the headline.
  final int headline;

  /// Colour of the key word.
  final int keyWord;

  /// Colour of the thread and its nodes.
  final int thread;

  /// How strong the thread is (1 is solid).
  final double threadOpacity;

  /// Colour of the hairline round an enlarged element.
  final int border;

  /// How dark the shadows under the phone and under an enlarged element are.
  final double shadowOpacity;

  /// Whether the phone gets a faint rim of light: only where the background is
  /// as dark as the phone's outline.
  final bool rim;
}

/// Measures of the frames, in pixels of a 1080 x 1920 picture.
class FrameDesign {
  const FrameDesign._();

  static const int pictureWidth = 1080;
  static const int pictureHeight = 1920;

  /// A set is eight pictures drawn side by side as one strip.
  static const int setSize = 8;

  /// Width of one picture in the side-by-side check of the store's list size
  /// (a quarter of the picture; 1080 / 4).
  static const int overviewWidth = 270;

  /// At most this share of the picture may be covered by the headline's boxes
  /// (Google's recommendation for taglines).
  static const double headlineMaxShare = 0.20;

  /// Headline: left edge, baseline of the first line and distance between the
  /// two baselines. The baselines are the same in every picture, whichever line
  /// holds the larger key word (the first line's box starts about 140 px from
  /// the top).
  static const double headlineLeft = 80;
  static const double headlineFirstBaseline = 232;
  static const double headlineLineGap = 136;

  /// Plain words: Inter, semibold. Key word: Instrument Serif, italic.
  static const double headlineFontSize = 92;
  static const double keyWordFontSize = 124;
  static const double headlineWeight = 600;

  /// The phone: bezel of the plain outline and its outer corner radius.
  static const double bezel = 14;
  static const double phoneCornerRadius = 64;

  /// An enlarged element is never nearer than this to the edge of its picture.
  static const double calloutMinInset = 24;
  static const double calloutCornerRadius = 36;
  static const double calloutBorderWidth = 2;

  /// The thread and its round nodes (the user asked on 2026-12-15 for a thread
  /// that reads as one deliberate line at store size, so 8 px, not the 5 px
  /// of Section 5.A, and nodes of radius 18).
  static const double threadWidth = 8;
  static const double nodeRadius = 18;

  /// The nodes sit this far from the edge between two pictures, on each side
  /// of it, so that no node is cut by the edge.
  static const double nodeInset = 54;
}

/// Where the phone stands in its picture.
class PhonePlacement {
  const PhonePlacement({
    required this.scale,
    required this.centerX,
    required this.top,
    required this.tiltDegrees,
  });

  /// How much the capture is scaled (0.78 makes a 1080 px capture 842 px).
  final double scale;

  /// Centre of the phone across the picture, before the tilt.
  final double centerX;

  /// Top edge of the phone's outline from the top of the picture, before the
  /// tilt.
  final double top;

  /// Clockwise lean in degrees, about the phone's centre.
  final double tiltDegrees;
}

/// The element of the screen that is shown again, larger, over its own place.
///
/// It is found either by screen-reader [labels] or, where the element has none
/// on the screen, by a measured [rect]: exactly one of the two is given.
class CalloutSpec {
  const CalloutSpec({
    this.labels = const [],
    this.rect,
    this.margin = 24,
    this.scale = 1,
    this.shiftX = 0,
    this.shiftY = 0,
    this.cornerRadius,
  });

  /// Patterns of the screen-reader labels recorded with the capture (matched
  /// as `matches()` in `capture_store_screenshots.py` does): the element is the
  /// union of the first label each pattern finds.
  final List<String> labels;

  /// The element's place as `[x1, y1, x2, y2]` in capture pixels, used instead
  /// of [labels]. Only for an element that has no label on the screen; every
  /// such callout says in its doc comment where the numbers come from.
  final List<int>? rect;

  /// Pixels of the capture added round the element (round the union of the
  /// labels' bounds, or round [rect]).
  final int margin;

  /// Size of the copy against the capture's pixels (1 is the capture's own
  /// size, 1.28 times what the phone shows).
  final double scale;

  /// Where the copy sits against the place of the element on the phone, in
  /// pixels of the picture.
  final double shiftX;
  final double shiftY;

  /// Corner radius of the copy in the picture; null is
  /// [FrameDesign.calloutCornerRadius]. Set to the radius of the element's own
  /// corners where the copy is exactly one card, so that no corner of the
  /// screen behind it shows.
  final double? cornerRadius;
}

/// One picture of the set.
class StoreFrame {
  const StoreFrame({
    required this.file,
    required this.scene,
    required this.background,
    required this.headlineLines,
    required this.keyWord,
    required this.phone,
    this.callouts = const [],
  });

  /// Name of the output, without `.png` (the spare lives in `extra/`).
  final String file;

  /// The raw capture, `<scene>.png`, and its labels, `<scene>.labels.json`.
  final String scene;

  final FrameBackground background;

  /// The headline in the two lines it is set in.
  final List<String> headlineLines;

  /// The one word of the headline that is set apart.
  final String keyWord;

  final PhonePlacement phone;
  final List<CalloutSpec> callouts;
}

/// The scenes the raw captures can have (the names the capture tool writes).
const List<String> knownScenes = [
  'synthesis_step',
  'lock_screen',
  'folders',
  'search',
  'change_style',
  'note',
  'edit_options',
  'private',
  'thoughts',
];

/// Words that must not be in a headline (Google Play, `STORE_PICTURE_PRINCIPLES.md`
/// Section 3, and the calls to action it advises against).
const List<String> bannedHeadlineWords = [
  'best',
  'top',
  'new',
  'free',
  'sale',
  'discount',
  'million',
  '#1',
  'download',
  'install',
  'ranking',
  'award',
];

/// The thread: one smooth wave across the whole strip, `centre + amplitude x
/// sin(2 pi x / period + phase)` in the strip's pixels, so that it crosses the
/// edge between two pictures at a slant and shows in the gaps beside the
/// phones.
class ThreadWave {
  const ThreadWave._();

  static const double centreY = 1200;
  static const double amplitude = 420;

  /// Two pictures to a full wave: the thread crosses every edge at a slant,
  /// high at one edge and low at the next.
  static const double period = 2160;
  static const double phase = 5.3;
}

const PhonePlacement _upright = PhonePlacement(
  scale: 0.78,
  centerX: 540,
  top: 470,
  tiltDegrees: 0,
);

const PhonePlacement _rightTwo = PhonePlacement(
  scale: 0.78,
  centerX: 540,
  top: 470,
  tiltDegrees: 2,
);

const PhonePlacement _rightTwoAndHalf = PhonePlacement(
  scale: 0.78,
  centerX: 540,
  top: 470,
  tiltDegrees: 2.5,
);

const PhonePlacement _leftTwoAndHalf = PhonePlacement(
  scale: 0.78,
  centerX: 540,
  top: 470,
  tiltDegrees: -2.5,
);

/// Picture 1: the whole example drawing of the introduction's step (the three
/// thoughts and the note). The screen reader reads it as one node.
const CalloutSpec _exampleDrawing = CalloutSpec(
  labels: ['Example. Three thoughts*'],
  margin: 12,
  scale: 0.95,
  shiftY: 16,
);

/// Picture 2: the notification's whole row. No label on screen (the Eudae mark
/// on its left has none, and no label covers the row), measured from the
/// capture on 2026-12-15. The row's own corners have a radius of about 72 px.
const CalloutSpec _notificationRow = CalloutSpec(
  rect: [42, 506, 1038, 737],
  margin: 0,
  cornerRadius: 74,
);

/// Picture 8: the three chips `No account`, `On this phone`, `Works offline`.
/// No label on screen (the step's drawing is hidden from the screen reader),
/// measured from the capture on 2026-12-15.
const CalloutSpec _privacyChips = CalloutSpec(
  rect: [275, 578, 805, 773],
  margin: 16,
);

/// The spare: the drawn card of the typed thought `#02` (`Written thought`).
/// No label on screen covers just the card (the label's node includes the gap
/// below it), measured from the capture on 2026-12-15. The card's own corners
/// have a radius of about 44 px.
const CalloutSpec _typedThought = CalloutSpec(
  rect: [42, 791, 1038, 1206],
  margin: 0,
  scale: 0.95,
  cornerRadius: 46,
);

/// The eight pictures, in the order of the store listing. The callouts'
/// label patterns are the exact labels of the captures' `<scene>.labels.json`
/// (release 1.0.0+4); a capture run with other labels needs them checked.
const List<StoreFrame> storeFrames = [
  StoreFrame(
    file: '01_thoughts_to_notes',
    scene: 'synthesis_step',
    background: FrameBackground.gold,
    headlineLines: ['Thoughts in.', 'Notes out.'],
    keyWord: 'Notes',
    phone: _rightTwoAndHalf,
    callouts: [_exampleDrawing],
  ),
  StoreFrame(
    file: '02_one_tap_even_locked',
    scene: 'lock_screen',
    background: FrameBackground.ink,
    headlineLines: ['One tap.', 'Even locked.'],
    keyWord: 'locked',
    phone: _upright,
    callouts: [_notificationRow],
  ),
  StoreFrame(
    file: '03_sorted_into_folders',
    scene: 'folders',
    background: FrameBackground.cream,
    headlineLines: ['Sorted into', 'folders.'],
    keyWord: 'folders',
    phone: _leftTwoAndHalf,
    callouts: [
      CalloutSpec(
        labels: ['Work', 'Clients', 'Projects'],
        margin: 0,
        scale: 0.88,
      ),
    ],
  ),
  StoreFrame(
    file: '04_find_any_thought',
    scene: 'search',
    background: FrameBackground.cream,
    headlineLines: ['Find any', 'thought.'],
    keyWord: 'thought',
    phone: _upright,
    callouts: [
      CalloutSpec(
        // No date in a pattern: the captures carry the day they were taken.
        labels: ['Thoughts\n#03*', "~#N-01 · Mom's birthday"],
        margin: 0,
        shiftY: 34,
      ),
    ],
  ),
  StoreFrame(
    file: '05_your_note_your_style',
    scene: 'change_style',
    background: FrameBackground.ink,
    headlineLines: ['Your note,', 'your style.'],
    keyWord: 'style',
    phone: _rightTwo,
    callouts: [
      CalloutSpec(
        labels: ['Organised*', 'Journal entry*', 'Original words*'],
        margin: 0,
        scale: 1.04,
        shiftX: 6,
        shiftY: -106,
      ),
    ],
  ),
  StoreFrame(
    file: '06_every_word_kept',
    scene: 'note',
    background: FrameBackground.cream,
    headlineLines: ['Every word,', 'kept.'],
    keyWord: 'kept',
    phone: _leftTwoAndHalf,
    callouts: [
      CalloutSpec(labels: ['#01', '#02', '#03'], margin: 0, shiftY: -24),
    ],
  ),
  StoreFrame(
    file: '07_you_stay_in_control',
    scene: 'edit_options',
    background: FrameBackground.cream,
    headlineLines: ['You stay in', 'control.'],
    keyWord: 'control',
    phone: _rightTwoAndHalf,
    callouts: [
      CalloutSpec(
        labels: [
          'Personal',
          'Style',
          'Edit text',
          'Merge',
          'Delete',
          'Copy note',
        ],
        margin: 8,
        scale: 0.9,
        shiftY: -8,
        cornerRadius: 20,
      ),
    ],
  ),
  StoreFrame(
    file: '08_private_by_design',
    scene: 'private',
    background: FrameBackground.gold,
    headlineLines: ['Private', 'by design.'],
    keyWord: 'Private',
    phone: _leftTwoAndHalf,
    callouts: [_privacyChips],
  ),
];

/// The ninth picture, made alone: the user chooses which one of the nine stays
/// out. It is drawn with the thread of the fourth picture's place.
const StoreFrame spareFrame = StoreFrame(
  file: 'extra/talk_or_type',
  scene: 'thoughts',
  background: FrameBackground.cream,
  headlineLines: ['Talk or', 'type.'],
  keyWord: 'type',
  phone: _rightTwo,
  callouts: [_typedThought],
);

/// The place of the thread the spare is drawn with (the fourth picture's).
const int spareThreadSlot = 3;

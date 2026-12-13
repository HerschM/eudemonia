import 'package:eudaemonia/features/ai_processing/audio_queue_item.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notices/domain/app_notice.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_progress.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_run_history.dart';
import 'package:eudaemonia/features/synthesis/application/thought_synthesis_state.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_hierarchy.dart';
import 'package:eudaemonia/features/synthesis/domain/note_style.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_cluster.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_model_profile.dart';

/// What the preview app holds: the thoughts of Capture, the notes of Synthesis written from them,
/// and the recordings still in the queue. All of it are production models, dated relative to
/// today so the day headers read `TODAY`, `YESTERDAY` and a date.
class PreviewDataSet {
  /// Every stored thought: the ones the notes were written from, the two still waiting and the one
  /// Synthesis could not write.
  final List<Note> thoughts;
  final List<SynthesisCluster> notes;

  /// A recording being transcribed and one whose transcription failed.
  final List<AudioQueueItem> queue;

  const PreviewDataSet({required this.thoughts, required this.notes, required this.queue});

  /// When the newest thought was made.
  DateTime get newest => [
        for (final t in thoughts) t.createdAt!,
        for (final q in queue) q.recordedAt,
      ].reduce((a, b) => a.isAfter(b) ? a : b);
}

/// Mock data of the preview app. One coherent set: every thought a note was written from is also
/// a stored thought, with the same id and daily number, so a Capture card's session link and a
/// note's list of thoughts lead to each other.
class SynthesisPreviewData {
  static FolderDefinition _default(String name) => defaultFolders.firstWhere((f) => f.name == name);

  /// The folders of the preview, with two levels (user decision 2026-12-07, `c-levels`, FR11.40):
  /// Work holds two project folders, listed right after it; Uncategorized is last.
  static final List<FolderDefinition> folders = [
    _default('Work'),
    const FolderDefinition(
      name: 'Atlas',
      description: 'the Atlas app; its sprints, bugs, releases and the people on the team.',
      // A style the pickers offer (owner's decision 2026-12-09), other than the usual one, so that the list shows one.
      defaultStyleId: originalWordsStyleId,
      parent: 'Work',
    ),
    const FolderDefinition(
      name: 'Billing',
      description: 'invoices, quotes and payments for clients.',
      parent: 'Work',
    ),
    _default('Personal'),
    _default('Journal'),
    _default('Uncategorized'),
  ];

  /// The folder names in list order, a folder inside another directly after it.
  static List<String> get folderNames => [for (final f in folders) f.name];

  /// Each folder that is inside another, with that folder's name.
  static Map<String, String> get folderParents => folderParentsOf(folders);

  static DateTime _at(int daysAgo, int hour, int minute) {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day - daysAgo, hour, minute);
  }

  /// Ids of the stored thoughts start here, clear of the ones the in-memory notes store hands out.
  static const int _firstThoughtId = 1000;

  static const String _tasks =
      '**Weekend errands**\n\n- [ ] Pick up the parcel.\n- [x] Call the dentist.\n- [ ] Buy almond milk.';
  static const String _bullets =
      '**Quarterly plan**\n\n**Tasks**\n- Prepare the deliverables before the 3 PM sync.\n- Send Marcus the roadmap.\n\n**Notes**\n- Platform leads join the call.';
  static const String _prose =
      'Walked home thinking about the move. The new flat is quiet and the rent is fair, but I still worry about the main road.';

  /// Eighteen notes over four days: every folder (Work holds Atlas and Billing), a checklist, a
  /// note waiting for its rewrite, one edited by hand, one in the user's own words (the model could not
  /// write it, Round 8, answer r8-01), unread and read ones. [thoughts] are what was said, oldest
  /// first; the note is the text written from them.
  static const List<_NoteSpec> _specs = [
    _NoteSpec('n24', 6, 0, 17, 'Work', '**Roadmap review**\n\n- Decide the order of the next three releases.\n- Ask design for the new empty states.',
        ['We need to decide the order of the next three releases before Friday.', 'Ask design for the new empty states, they said a draft is ready.', 'I think the order matters more than the dates.'],
        unread: true),
    _NoteSpec('n23', 5, 0, 15, 'Personal', _tasks,
        ['Pick up the parcel on Saturday and buy almond milk.', 'Oh, and call the dentist. I already did, so tick that one.'],
        unread: true),
    _NoteSpec('n22', 4, 0, 13, 'Journal', _prose, [_prose]),
    _NoteSpec('n21', 3, 0, 11, 'Work', _bullets,
        ['Prepare the deliverables before the three PM sync.', 'Send Marcus the roadmap.', 'The platform leads join the call.'],
        reprocessing: true),
    _NoteSpec('n20', 2, 0, 9, 'Personal', '**Birthday gift ideas**\n\nA book about sailing, concert tickets in spring. Ask Mia first.',
        ['Gift idea for Mia, a book about sailing.', 'Concert tickets in spring would be nice too.'],
        style: manualStyleId),
    _NoteSpec('n19', 1, 0, 8, 'Uncategorized', 'Remember the umbrella tomorrow, rain from the afternoon.',
        ['Remember the umbrella tomorrow, rain from the afternoon.'],
        written: true),
    _NoteSpec('n18', 4, 1, 18, 'Atlas', '**Client call follow-up**\n\n- Send the revised quote.\n- Book a demo for Thursday.',
        ['After the client call, send the revised quote.', 'Book a demo for Thursday.'],
        unread: true),
    _NoteSpec('n17', 3, 1, 16, 'Journal', '**Evening reflection**\n\nA slow day, but the walk helped. I should sleep earlier this week.',
        ['A slow day, but the walk helped. I should sleep earlier this week.']),
    _NoteSpec('n16', 2, 1, 12, 'Personal', '**Groceries**\n\n- Oats.\n- Eggs.\n- Lemons.', ['Oats, eggs and lemons.']),
    _NoteSpec('n15', 1, 1, 9, 'Atlas', '**Standup notes**\n\n- Blocked on the staging build.\n- Pairing with Sam after lunch.',
        ['I am blocked on the staging build.', 'Pairing with Sam after lunch.']),
    // The model's title over the thought exactly as said, marked `In your own words`, with `Write again`.
    // Last of its day, so the daily numbers of every other thought stay as they were.
    _NoteSpec('n25', 5, 3, 20, 'Personal', '**Plumber visit**\n\nThe plumber said Thursday again for the leaking tap and I have to be home from nine, so I will move my call with Anna to the afternoon.',
        ['The plumber said Thursday again for the leaking tap and I have to be home from nine, so I will move my call with Anna to the afternoon.'],
        style: ownWordsStyleId),
    _NoteSpec('n14', 4, 3, 19, 'Personal', '**Trip planning**\n\n- Book the train before Friday.\n- Check the hotel cancellation terms.',
        ['Book the train before Friday.', 'Check the hotel cancellation terms first.']),
    _NoteSpec('n13', 3, 3, 14, 'Billing', '**Hiring**\n\n- Two interviews on Monday.\n- Send the take-home task.',
        ['Two interviews on Monday.', 'Send the take-home task to both of them.']),
    _NoteSpec('n12', 2, 3, 10, 'Journal', '**Morning pages**\n\nWoke up early and felt calm.', ['Woke up early and felt calm.']),
    _NoteSpec('n11', 1, 3, 8, 'Uncategorized', 'Idea: a shelf above the desk for the plants.', ['Idea, a shelf above the desk for the plants.']),
    _NoteSpec('n10', 3, 4, 17, 'Work', '**Budget**\n\n- Cut the unused licences.\n- Review the cloud bill.',
        ['Cut the unused licences.', 'Review the cloud bill this month.']),
    _NoteSpec('n09', 2, 4, 13, 'Personal', '**Gym plan**\n\n- Three sessions a week.\n- Start with legs on Monday.',
        ['Three sessions a week is enough.', 'Start with legs on Monday.']),
    _NoteSpec('n08', 1, 4, 9, 'Journal', '**Gratitude**\n\nThankful for the quiet morning and good coffee.',
        ['Thankful for the quiet morning and good coffee.']),
  ];

  /// The stored messages the preview starts with (Round 8, decision 5), beside the three it derives
  /// from [data] (the thought Synthesis could not write, the recording that could not be
  /// transcribed, the notes not read yet): a rewrite of a Journal note that was refused, and a run
  /// that failed. Both a while ago, and neither seen.
  static List<AppNotice> messages(PreviewDataSet data) {
    final journal = data.notes.firstWhere((n) => n.folder == 'Journal');
    return [
      AppNotice.rewriteFailed(
        clusterId: journal.clusterId,
        label: journal.sequenceNumber,
        styleId: 'journal',
        styleLabel: noteStyleLabel('journal'),
        rewrite: RewriteFailureKind.styleChange,
        time: DateTime.now().subtract(const Duration(minutes: 25)),
      ),
      AppNotice.runFailed(time: DateTime.now().subtract(const Duration(minutes: 40))),
    ];
  }

  /// A fresh copy of the data set. Stored thoughts are mutable, so every preview world builds its own.
  static PreviewDataSet build() {
    var nextId = _firstThoughtId;

    // The thoughts a note was written from.
    final synthesized = <_NoteSpec, List<Note>>{};
    for (final spec in _specs) {
      final start = _at(spec.daysAgo, spec.hour, 5);
      synthesized[spec] = [
        for (var i = 0; i < spec.thoughts.length; i++)
          Note(
            rawText: spec.thoughts[i],
            correctedText: spec.thoughts[i],
            createdAt: start.add(Duration(minutes: 4 * i)),
            state: ThoughtState.synthesized,
            isRead: true,
            isWritten: spec.written,
            originalAudioPath: spec.written ? null : '/preview/recordings/rec_${nextId + i}.wav',
          )..id = nextId + i,
      ];
      nextId += spec.thoughts.length;
    }

    // Two thoughts waiting for the next synthesis, one of them typed.
    final waiting = [
      Note(
        rawText: 'Renew the passport before the trip, the form takes three weeks.',
        correctedText: 'Renew the passport before the trip, the form takes three weeks.',
        createdAt: _at(0, 17, 40),
        isWritten: true,
      )..id = nextId++,
      Note(
        rawText: 'Maybe ask Sam whether the staging build can wait until Monday.',
        correctedText: 'Maybe ask Sam whether the staging build can wait until Monday.',
        createdAt: _at(0, 18, 15),
        originalAudioPath: '/preview/recordings/rec_$nextId.wav',
      )..id = nextId++,
    ];

    // A thought the model could not write into a note (Round 8, decision 4): from its first failure
    // it is listed under Failed, with what happened and a way to try again. Yesterday evening, after
    // the others of that day, so that the daily numbers of every other thought stay as they were.
    final unwritten = Note(
      rawText: 'Sam said the vendor invoice shows two different totals, check both before paying.',
      correctedText: 'Sam said the vendor invoice shows two different totals, check both before paying.',
      createdAt: _at(1, 20, 10),
      originalAudioPath: '/preview/recordings/rec_$nextId.wav',
      failureReason: synthesisFailureReply,
      isRead: true,
    )..id = nextId++;

    // A recording being transcribed and one that failed: they live in the queue, not in the store.
    final queue = [
      AudioQueueItem(
        id: '9001',
        audioFilePath: '/preview/recordings/rec_9001.wav',
        recordedAt: _at(0, 18, 30),
        status: AudioQueueStatus.failed,
        errorMessage: 'Speech recognition stopped unexpectedly.',
      ),
      AudioQueueItem(
        id: '9002',
        audioFilePath: '/preview/recordings/rec_9002.wav',
        recordedAt: _at(0, 19, 0),
        status: AudioQueueStatus.transcribing,
      ),
    ];

    final stored = [for (final list in synthesized.values) ...list, ...waiting, unwritten];
    _numberByDay(stored, queue);

    return PreviewDataSet(
      thoughts: stored,
      notes: [
        for (final spec in _specs) spec.toCluster([for (final n in synthesized[spec]!) SynthesisOriginNote.fromNote(n)]),
      ],
      queue: queue,
    );
  }

  /// What a user who has just begun holds (the `hints` entry, Round 8, decision 10): two thoughts
  /// captured today and waiting for Synthesis, one spoken and one typed, and no note, no recording in the
  /// queue, no thought that failed. Invented, like the rest.
  static PreviewDataSet freshUser() {
    final waiting = [
      Note(
        rawText: 'Call the venue about the Saturday booking and ask whether the projector is included.',
        correctedText: 'Call the venue about the Saturday booking and ask whether the projector is included.',
        createdAt: _at(0, 9, 10),
        dailySequenceNumber: 1,
        originalAudioPath: '/preview/recordings/rec_$_firstThoughtId.wav',
      )..id = _firstThoughtId,
      Note(
        rawText: 'Send the updated programme to Priya before noon.',
        correctedText: 'Send the updated programme to Priya before noon.',
        createdAt: _at(0, 9, 32),
        dailySequenceNumber: 2,
        isWritten: true,
      )..id = _firstThoughtId + 1,
    ];
    return PreviewDataSet(thoughts: waiting, notes: const [], queue: const []);
  }

  /// What a user holds who has captured twenty-two thoughts and has not written a note yet (the `feedback card`
  /// entry, TASK-161; the card comes after 20 thoughts, TASK-164): spoken and typed thoughts of three days, all
  /// read, none part of a note, so the app opens on Thoughts, where the card that asks for feedback shows under
  /// the newest. Invented, like the rest.
  static PreviewDataSet feedbackAsk() {
    const texts = [
      'Order the new filter for the kitchen tap before the weekend.',
      'The landlord said the heating gets serviced on Tuesday morning.',
      'Idea for the newsletter: one small thing I learned each week.',
      'Ask Priya whether the programme needs a second proofread.',
      'Book the dentist, any day after the fifteenth.',
      'The walk by the river at six was the best part of the day.',
      'Remember to back up the photos from the trip.',
      'Tell Sam the staging build can wait until Monday.',
      'Try the lentil soup from the blue cookbook on Sunday.',
      'The quote from the printer is lower than expected, accept it.',
      'Look into a standing desk, the back has been complaining.',
      'Call Mum about the visit, she suggested the second weekend.',
      'Cancel the streaming subscription I no longer use.',
      'A shorter title for the talk: what small teams get right.',
      'Water the plants on the balcony, the basil especially.',
      'Pick up the dry cleaning on the way back from the station.',
      'Ask the landlord about the broken latch on the back door.',
      'The playlist for the long drive needs more quiet songs.',
      'Renew the library card before it expires on the thirtieth.',
      'A note to self: stop saying yes to Thursday evening calls.',
      'Plan the surprise for Mia, something near the water.',
      'Send the invoice to the venue before noon.',
    ];
    // A thought every hour and a half or so, the newest twenty minutes ago: whenever the preview is looked at,
    // none of them lies in the future, and the list runs over three days.
    final newest = DateTime.now().subtract(const Duration(minutes: 20));
    final thoughts = <Note>[
      for (var i = 0; i < texts.length; i++)
        Note(
          rawText: texts[i],
          correctedText: texts[i],
          createdAt: newest.subtract(Duration(minutes: 95 * (texts.length - 1 - i))),
          isRead: true,
          isWritten: i % 5 == 3,
          originalAudioPath: i % 5 == 3 ? null : '/preview/recordings/rec_${_firstThoughtId + i}.wav',
        )..id = _firstThoughtId + i,
    ];
    _numberByDay(thoughts, const []);
    return PreviewDataSet(thoughts: thoughts, notes: const [], queue: const []);
  }

  /// What a user holds who has captured more than twenty thoughts, has notes, and has not answered the card that
  /// asks for feedback (the `feedback card on Notes` entry, TASK-164): the thoughts and notes of [build], so the
  /// app opens on Notes, where the card shows at the top of the list. Without the recording being transcribed:
  /// the card waits for a thought on its way (the recording that failed stays, it does not hold the card back).
  static PreviewDataSet feedbackAskWithNotes() {
    final data = build();
    return PreviewDataSet(
      thoughts: data.thoughts,
      notes: data.notes,
      queue: [for (final item in data.queue) if (item.status != AudioQueueStatus.transcribing) item],
    );
  }

  /// A dozen invented earlier runs of the preview's writing model (`SynthesisModelProfile.qwen3_4b`),
  /// over the last twelve days, as the phone would have measured them (`SynthesisRunRecord`): from
  /// 70 to 175 words, taking about 0.8 seconds a word. Twelve are enough for the app to give a range
  /// (ten back it), so the `usually` line of a run shows one. Nothing here is stored anywhere: the
  /// preview's history is in memory.
  static List<SynthesisRunRecord> runHistory() {
    const words = [70, 95, 120, 150, 85, 110, 175, 130, 100, 160, 90, 140];
    const seconds = [58, 77, 96, 132, 70, 88, 160, 104, 79, 138, 75, 118];
    return [
      for (var i = 0; i < words.length; i++)
        SynthesisRunRecord(
          modelFile: SynthesisModelProfile.qwen3_4b.modelFileName,
          words: words[i],
          thoughts: 2 + i % 4,
          notes: 1 + i % 2,
          seconds: seconds[i],
          foreground: true,
          at: _at(words.length - i, 9 + i % 8, 10 + 3 * i),
        ),
    ];
  }

  /// The daily numbers (`#01`, `#02`, ...) of every thought of a day, oldest first, the recordings
  /// in the queue included: one counter for them all, as in the app.
  static void _numberByDay(List<Note> thoughts, List<AudioQueueItem> queue) {
    final byDay = <DateTime, List<({DateTime at, void Function(int) set})>>{};
    DateTime dayOf(DateTime t) => DateTime(t.year, t.month, t.day);
    for (final n in thoughts) {
      byDay.putIfAbsent(dayOf(n.createdAt!), () => []).add((at: n.createdAt!, set: (v) => n.dailySequenceNumber = v));
    }
    for (final q in queue) {
      byDay.putIfAbsent(dayOf(q.recordedAt), () => []).add((at: q.recordedAt, set: (v) => q.sequenceNumber = v));
    }
    for (final day in byDay.values) {
      day.sort((a, b) => a.at.compareTo(b.at));
      for (var i = 0; i < day.length; i++) {
        day[i].set(i + 1);
      }
    }
  }
}

/// A Synthesis run held at one moment, for the entry that shows a run without waiting for one: it
/// has been going 1:10 and is writing the second of three notes. [now] is the moment of the picture;
/// the world's run clock stays there, so the time so far reads the same whenever it is looked at.
class PreviewFrozenRun {
  static const Duration elapsed = Duration(minutes: 1, seconds: 10);

  /// The words the run reads: what the estimate of the invented history is scaled to.
  static const int words = 100;

  final DateTime now;

  PreviewFrozenRun() : now = DateTime.now();

  SynthesisProgress get progress => SynthesisProgress(
        step: SynthesisStep.writing,
        words: words,
        modelFile: SynthesisModelProfile.qwen3_4b.modelFileName,
        startedAt: now.subtract(elapsed),
        index: 2,
        total: 3,
      );

  /// The app reading its instruction texts into the writing model (Round 8, answer r8-07 of the user): the
  /// third of four, 0:45 in, with no word to read.
  SynthesisProgress get reading => SynthesisProgress(
        step: SynthesisStep.readingInstructions,
        words: 0,
        modelFile: SynthesisModelProfile.qwen3_4b.modelFileName,
        startedAt: now.subtract(const Duration(seconds: 45)),
        index: 3,
        total: 4,
      );
}

/// One note of the preview and what was said to make it.
class _NoteSpec {
  final String id;
  final int number;
  final int daysAgo;
  final int hour;
  final String folder;
  final String content;
  final List<String> thoughts;
  final bool unread;
  final String style;
  final bool reprocessing;

  /// The thoughts were typed, not spoken.
  final bool written;

  const _NoteSpec(
    this.id,
    this.number,
    this.daysAgo,
    this.hour,
    this.folder,
    this.content,
    this.thoughts, {
    this.unread = false,
    this.style = defaultNoteStyleId,
    this.reprocessing = false,
    this.written = false,
  });

  SynthesisCluster toCluster(List<SynthesisOriginNote> origins) => SynthesisCluster(
        clusterId: id,
        sequenceNumber: '#S-${number.toString().padLeft(2, '0')}',
        folder: folder,
        synthesizedContent: content,
        sessionStart: origins.first.timestamp,
        sessionEnd: origins.last.timestamp,
        sessionDuration: origins.last.timestamp.difference(origins.first.timestamp),
        originNotes: origins,
        appliedStyleId: style,
        isUnread: unread,
        isReprocessing: reprocessing,
      );
}

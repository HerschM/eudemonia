import 'package:eudaemonia/features/introduction/domain/introduction_content.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_cluster.dart';
import 'synthesis_preview_data.dart';

/// What the app holds in the pictures of the store listing (the user, 2026-12-14: "for the screenshots keep
/// the example of mom's birthday itself. don't let any other information creep in."): the example of the
/// introduction. Every word of it comes from `IntroductionExample`, which is a real output of the app's
/// writing pipeline, so the pictures show the same three thoughts and the same note a new user is shown
/// first, and no text is typed here a second time.
///
/// Two things were added on the user's word the same day, and nothing else may be:
/// - folders inside a folder, for the picture of the folders ("in the folder view show a nested folder view
///   instead of the default current view"): [insideWork];
/// - a second note, in the one picture of the actions of a note, because `Merge` shows only when there is
///   another note ("add a small note so that we can see the merge option"): [secondNote].
class StoreListingData {
  StoreListingData._();

  /// The two folders inside `Work`: plain names any trade has. Invented; they hold no note.
  static const List<FolderDefinition> insideWork = [
    FolderDefinition(
      name: 'Clients',
      description: 'the people and companies the work is done for: what they ask for, meetings with them, invoices.',
      parent: workFolderName,
    ),
    FolderDefinition(
      name: 'Projects',
      description: 'what is being built or delivered: plans, deadlines, next steps.',
      parent: workFolderName,
    ),
  ];

  /// The folders of a new install, in their order, with [insideWork] directly after `Work`.
  static final List<FolderDefinition> folders = [
    for (final folder in defaultFolders) ...[folder, if (folder.name == workFolderName) ...insideWork],
  ];

  /// The minutes after nine in the morning, today, at which the three thoughts were captured.
  static const List<int> minutes = [12, 13, 15];

  /// The note as the app stores it: the title, the text and the tasks as open boxes under their heading.
  static String get noteContent => [
        '**${IntroductionExample.noteTitle}**',
        '',
        IntroductionExample.noteText,
        '',
        '**${IntroductionExample.noteHeading}**',
        for (final task in IntroductionExample.noteTasks) '- [ ] $task',
      ].join('\n');

  /// The second note, of the day before. Like the example it is a real output of the app's writing pipeline:
  /// the same run of 2026-12-12 (Qwen3 4B, the shipped profile) wrote it from these three invented thoughts
  /// (session `intro-c-tap`, `TASKS.md` TASK-156 and TASK-167). Not a word of it is changed.
  static const secondNoteThoughts = <IntroductionExampleThought>[
    IntroductionExampleThought(written: false, text: 'The kitchen tap is dripping again.'),
    IntroductionExampleThought(written: false, text: 'The plumber can come on Thursday after four.'),
    IntroductionExampleThought(written: true, text: 'Buy a new washer before he comes'),
  ];
  static const secondNoteContent = '**Kitchen tap**\n\nThe kitchen tap is dripping again.\n\n'
      '- The plumber can come on Thursday after four.\n\n**To do**\n- [ ] Buy a new washer before he comes.';

  /// A fresh copy: three thoughts of this morning, read and part of the one note; nothing waits, nothing
  /// failed, no recording is in the queue. With [secondNote], the note of yesterday and its three thoughts too.
  static PreviewDataSet build({bool secondNote = false}) {
    final now = DateTime.now();
    final today = _session(
      day: DateTime(now.year, now.month, now.day),
      firstId: 1000,
      clusterId: 'store-listing-note',
      thoughts: IntroductionExample.thoughts,
      folder: IntroductionExample.folder,
      content: noteContent,
    );
    final yesterday = !secondNote
        ? null
        : _session(
            day: DateTime(now.year, now.month, now.day - 1),
            firstId: 1100,
            clusterId: 'store-listing-second-note',
            thoughts: secondNoteThoughts,
            folder: IntroductionExample.folder,
            content: secondNoteContent,
          );
    return PreviewDataSet(
      thoughts: [...?yesterday?.thoughts, ...today.thoughts],
      notes: [today.note, if (yesterday != null) yesterday.note],
      queue: const [],
    );
  }

  /// Three thoughts of [day] at the [minutes] after nine, and the note written from them: the first of its day.
  static ({List<Note> thoughts, SynthesisCluster note}) _session({
    required DateTime day,
    required int firstId,
    required String clusterId,
    required List<IntroductionExampleThought> thoughts,
    required String folder,
    required String content,
  }) {
    final stored = <Note>[
      for (final (i, thought) in thoughts.indexed)
        Note(
          rawText: thought.text,
          correctedText: thought.text,
          createdAt: DateTime(day.year, day.month, day.day, 9, minutes[i]),
          state: ThoughtState.synthesized,
          isRead: true,
          isWritten: thought.written,
          dailySequenceNumber: i + 1,
          originalAudioPath: thought.written ? null : '/preview/recordings/store_${firstId + i}.wav',
        )..id = firstId + i,
    ];
    final origins = [for (final thought in stored) SynthesisOriginNote.fromNote(thought)];
    return (
      thoughts: stored,
      note: SynthesisCluster(
        clusterId: clusterId,
        sequenceNumber: '#S-01',
        folder: folder,
        synthesizedContent: content,
        sessionStart: origins.first.timestamp,
        sessionEnd: origins.last.timestamp,
        sessionDuration: origins.last.timestamp.difference(origins.first.timestamp),
        originNotes: origins,
      ),
    );
  }
}

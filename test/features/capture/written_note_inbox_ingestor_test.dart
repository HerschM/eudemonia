import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/core/logger/app_logger.dart';
import 'package:eudaemonia/features/capture/written_note_capture.dart';
import 'package:eudaemonia/features/capture/written_note_inbox_ingestor.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';

/// Keeps what the ingestor logs, so a skipped file can be seen to be reported.
class _RecordingLogger extends AppLogger {
  final List<String> errors = [];

  _RecordingLogger(File logFile) : super(logFileResolver: () async => logFile);

  @override
  Future<void> error(String message, {dynamic error, StackTrace? stackTrace}) async => errors.add(message);
}

void main() {
  late Directory documents;
  late Directory inbox;
  late NotesRepository repo;
  late _RecordingLogger logger;
  late int savedSignals;

  /// Called by [WrittenNoteCapture] for every thought it numbers; tests may hold it.
  Future<void> Function()? numbering;

  final base = DateTime(2026, 11, 28, 9);
  int at(int minutes) => base.add(Duration(minutes: minutes)).millisecondsSinceEpoch;

  WrittenNoteInboxIngestor ingestor() => WrittenNoteInboxIngestor(
        capture: WrittenNoteCapture(
          notes: repo,
          nextSequenceNumber: (day) async {
            await numbering?.call();
            return (await repo.maxDailySequenceFor(day)) + 1;
          },
          onSaved: () => savedSignals++,
        ),
        notes: repo,
        documentsDirectory: () async => documents,
        logger: logger,
      );

  File write(String name, String text) => File('${inbox.path}/$name')..writeAsStringSync(text);

  List<String> inboxNames() =>
      inbox.existsSync() ? (inbox.listSync().map((e) => e.uri.pathSegments.last).toList()..sort()) : [];

  setUp(() async {
    documents = await Directory.systemTemp.createTemp('written_inbox_test');
    inbox = Directory('${documents.path}/${WrittenNoteInboxIngestor.inboxDirectoryName}')..createSync();
    repo = NotesRepository();
    logger = _RecordingLogger(File('${documents.path}/log.txt'));
    savedSignals = 0;
    numbering = null;
  });

  tearDown(() async {
    if (await documents.exists()) await documents.delete(recursive: true);
  });

  test('the inbox is the directory native writes to, beside the audio inbox', () {
    expect(WrittenNoteInboxIngestor.inboxDirectoryName, 'written_note_inbox');
  });

  test('saves each waiting note as a written thought created when it was typed, then deletes it', () async {
    write('${at(5)}.txt', '  Call the plumber about the tap.\n');

    await ingestor().ingestPending();

    final note = (await repo.getAllNotes()).single;
    expect(note.correctedText, 'Call the plumber about the tap.');
    expect(note.rawText, 'Call the plumber about the tap.');
    expect(note.isWritten, isTrue);
    expect(note.isRead, isTrue);
    expect(note.state, ThoughtState.processed);
    expect(note.originalAudioPath, isNull);
    expect(note.createdAt, DateTime.fromMillisecondsSinceEpoch(at(5)));
    expect(note.dailySequenceNumber, 1);
    expect(savedSignals, 1);
    expect(inboxNames(), isEmpty);
  });

  test('keeps the text exactly as typed, in UTF-8', () async {
    File('${inbox.path}/${at(1)}.txt').writeAsBytesSync(utf8.encode('Café with Zoë — 日本 trip'));

    await ingestor().ingestPending();

    expect((await repo.getAllNotes()).single.correctedText, 'Café with Zoë — 日本 trip');
  });

  test('ingests oldest first, so the daily numbers follow the order the notes were typed', () async {
    write('${at(30)}.txt', 'Third');
    write('${at(10)}.txt', 'First');
    write('${at(20)}.txt', 'Second');

    await ingestor().ingestPending();

    final notes = (await repo.getAllNotes())..sort((a, b) => a.createdAt!.compareTo(b.createdAt!));
    expect(notes.map((n) => n.correctedText), ['First', 'Second', 'Third']);
    expect(notes.map((n) => n.dailySequenceNumber), [1, 2, 3]);
    expect(inboxNames(), isEmpty);
  });

  test('ignores parts still being written and files that are not notes', () async {
    write('${at(1)}.txt.part', 'Still being written');
    write('notes.txt', 'Not a note');
    write('${at(2)}.wav', 'Not a note either');

    await ingestor().ingestPending();

    expect(await repo.getAllNotes(), isEmpty);
    expect(inboxNames(), ['${at(1)}.txt.part', '${at(2)}.wav', 'notes.txt']..sort());
  });

  test('a note already saved before the app died is only deleted, never saved twice', () async {
    final createdAt = DateTime.fromMillisecondsSinceEpoch(at(5));
    await repo.saveNote(Note(
      rawText: 'Saved once.',
      correctedText: 'Saved once.',
      createdAt: createdAt,
      dailySequenceNumber: 1,
      state: ThoughtState.processed,
      isRead: true,
      isWritten: true,
    ));
    write('${at(5)}.txt', 'Saved once.');

    await ingestor().ingestPending();

    expect((await repo.getAllNotes()).single.correctedText, 'Saved once.');
    expect(savedSignals, 0);
    expect(inboxNames(), isEmpty);
  });

  test('a spoken thought at the same instant does not hide a written note', () async {
    await repo.saveNote(Note(
      correctedText: 'Spoken.',
      createdAt: DateTime.fromMillisecondsSinceEpoch(at(5)),
      dailySequenceNumber: 1,
      originalAudioPath: '/a.wav',
    ));
    write('${at(5)}.txt', 'Typed.');

    await ingestor().ingestPending();

    expect((await repo.getAllNotes()).where((n) => n.isWritten).single.correctedText, 'Typed.');
  });

  test('running again finds nothing left to save', () async {
    write('${at(5)}.txt', 'Once.');
    final ingest = ingestor();

    await ingest.ingestPending();
    await ingest.ingestPending();

    expect((await repo.getAllNotes()), hasLength(1));
  });

  test('an empty or whitespace-only note is deleted without saving anything', () async {
    write('${at(1)}.txt', '');
    write('${at(2)}.txt', '  \n\t ');

    await ingestor().ingestPending();

    expect(await repo.getAllNotes(), isEmpty);
    expect(savedSignals, 0);
    expect(inboxNames(), isEmpty);
  });

  test('one unreadable file is logged and kept; the others are still saved', () async {
    write('${at(1)}.txt', 'Before');
    File('${inbox.path}/${at(2)}.txt').writeAsBytesSync([0xC3, 0x28, 0xFF, 0xFE]);
    write('${at(3)}.txt', 'After');

    await ingestor().ingestPending();

    final texts = (await repo.getAllNotes()).map((n) => n.correctedText).toSet();
    expect(texts, {'Before', 'After'});
    expect(inboxNames(), ['${at(2)}.txt']);
    expect(logger.errors.single, contains('${at(2)}.txt'));
  });

  test('a missing inbox is nothing to do', () async {
    await inbox.delete(recursive: true);

    await ingestor().ingestPending();

    expect(await repo.getAllNotes(), isEmpty);
    expect(logger.errors, isEmpty);
  });

  test('runs never overlap: a second run waits and finds the note already saved', () async {
    write('${at(5)}.txt', 'Only once.');
    final gate = Completer<void>();
    var inFlight = 0;
    var maxInFlight = 0;
    numbering = () async {
      inFlight++;
      if (inFlight > maxInFlight) maxInFlight = inFlight;
      await gate.future;
      inFlight--;
    };
    final ingest = ingestor();

    final first = ingest.ingestPending();
    final second = ingest.ingestPending();
    await pumpEventQueue();
    gate.complete();
    await Future.wait([first, second]);

    expect(maxInFlight, 1);
    expect((await repo.getAllNotes()).single.correctedText, 'Only once.');
    expect(inboxNames(), isEmpty);
  });
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/core/logger/app_logger.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/notices/application/notice_log.dart';
import 'package:eudaemonia/features/notices/application/notice_log_store.dart';
import 'package:eudaemonia/features/notices/application/notices.dart';
import 'package:eudaemonia/features/notices/domain/app_notice.dart';
import 'package:eudaemonia/features/notices/presentation/notice_texts.dart';
import 'package:eudaemonia/features/synthesis/application/session_actions.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_runner.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_session_store.dart';
import 'package:eudaemonia/features/synthesis/domain/note_style.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_cluster.dart';

import 'notice_test_support.dart';

class _QuietLogger extends AppLogger {
  @override
  Future<void> info(String message) async {}

  @override
  Future<void> warning(String message) async {}

  @override
  Future<void> error(String message, {dynamic error, StackTrace? stackTrace}) async {}
}

/// Takes the runs the actions start and never finishes one: the test says how a rewrite ended.
class _Runner implements SynthesisRunner {
  int runs = 0;

  @override
  Future<SynthesisRunResult> run({required bool manual}) async {
    runs++;
    return SynthesisRunResult.busy;
  }

  @override
  Future<void> stopRewrite(String clusterId) async {}

  @override
  bool get isRunning => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

SynthesisCluster _note(String id, String number, {String style = defaultNoteStyleId}) => SynthesisCluster(
      clusterId: id,
      sequenceNumber: number,
      folder: 'Work',
      synthesizedContent: '**Title**\n\n- A point.',
      sessionStart: DateTime(2026, 12, 12, 9),
      sessionEnd: DateTime(2026, 12, 12, 9),
      sessionDuration: Duration.zero,
      originNotes: [
        SynthesisOriginNote(id: 1, formattedSequence: '#01', cleanedText: 'A point.', timestamp: DateTime(2026, 12, 12, 9)),
      ],
      appliedStyleId: style,
    );

// Round 8, decision 5: "I tried changing the 'Relationship issues' notes to 'Journal entry' style. The app
// said rewriting for some time and then finished processing but kept the note in 'organised' style itself.
// There was no identifier showing that the requested action had failed." A rewrite that ends with the note
// unchanged is a message in the list, also when no Synthesis screen is mounted.
void main() {
  late ProviderContainer container;
  late _Runner runner;
  late InMemoryNoticeLogStore store;

  Future<SessionActions> start(List<SynthesisCluster> notes) async {
    runner = _Runner();
    store = InMemoryNoticeLogStore();
    container = ProviderContainer(overrides: [
      notesRepositoryProvider.overrideWithValue(NotesRepository()),
      noticeLogStoreProvider.overrideWithValue(store),
      appLoggerProvider.overrideWithValue(_QuietLogger()),
      synthesisSessionStoreProvider.overrideWithValue(SynthesisSessionStore()),
      synthesisRepositoryProvider.overrideWith(() => SynthesisRepository(notes)),
      synthesisRunnerProvider.overrideWithValue(runner),
    ]);
    addTearDown(container.dispose);
    await container.read(noticeLogProvider.notifier).ready;
    return container.read(sessionActionsProvider);
  }

  List<AppNotice> events() => container.read(noticeLogProvider).events;

  String? sayings() => events().isEmpty ? null : describeNotice(events().single);

  test('a style change that was rejected is a message with the note and the style, and the note keeps its style', () async {
    final actions = await start([_note('c1', '#S-01')]);
    await actions.applyStyle('c1', 'journal');
    expect(container.read(synthesisRepositoryProvider).single.appliedStyleId, 'journal');

    actions.rewriteFinished('c1', 'journal', noValidReply);

    // TASK-163 (the user, 2026-12-14): a note's label reads #N-NN and the older words are gone.
    expect(sayings(), '#N-01 could not be rewritten as Journal entry. It is unchanged.');
    expect(events().single.rewrite, RewriteFailureKind.styleChange);
    expect(events().single.seen, isFalse);
    expect(container.read(synthesisRepositoryProvider).single.appliedStyleId, defaultNoteStyleId);
  });

  test('the SnackBar notice of a rejected style change is published exactly as before', () async {
    final actions = await start([_note('c1', '#S-01')]);
    await actions.applyStyle('c1', 'journal');

    actions.rewriteFinished('c1', 'journal', noValidReply);

    expect(container.read(restyleNoticeProvider)?.message, 'Could not rewrite this note as "Journal entry". It is unchanged.');
  });

  test('the message stays when no Synthesis screen is mounted and comes with a dot the user has not seen', () async {
    final actions = await start([_note('c1', '#S-01')]);
    container.listen(unseenFailureCountProvider, (_, _) {});
    await actions.applyStyle('c1', 'journal');

    actions.rewriteFinished('c1', 'journal', noValidReply);

    expect(container.read(unseenFailureCountProvider), 1);
  });

  test('a later successful rewrite of that note removes the message', () async {
    final actions = await start([_note('c1', '#S-01')]);
    await actions.applyStyle('c1', 'journal');
    actions.rewriteFinished('c1', 'journal', noValidReply);
    expect(events(), hasLength(1));

    await actions.applyStyle('c1', 'concise');
    actions.rewriteFinished('c1', 'concise', null);

    expect(events(), isEmpty);
  });

  test('a rewrite that ended without a SnackBar still leaves a message: a thought changed, nothing to undo', () async {
    final actions = await start([_note('c1', '#S-01')]);

    actions.rewriteFinished('c1', defaultNoteStyleId, noValidReply);

    expect(sayings(), '#N-01 could not be written again. It is unchanged.');
    expect(events().single.rewrite, RewriteFailureKind.again);
    expect(container.read(restyleNoticeProvider), isNull, reason: 'no SnackBar before, none now');
  });

  test('Write again that failed says it could not be written again, and still shows its SnackBar', () async {
    final actions = await start([_note('c1', '#S-01', style: 'journal')]);
    await actions.applyStyle('c1', 'journal');

    actions.rewriteFinished('c1', 'journal', noValidReply);

    expect(sayings(), '#N-01 could not be written again. It is unchanged.');
    expect(container.read(restyleNoticeProvider)?.message, 'Could not rewrite this note as "Journal entry". It is unchanged.');
  });

  test('a note too long for a short summary keeps its own sentence, with the note in front', () async {
    final actions = await start([_note('c1', '#S-04')]);
    await actions.applyStyle('c1', 'concise');

    actions.rewriteFinished('c1', 'concise', tooLongForShortSummary);

    expect(sayings(), '#N-04: This note is too long for a short summary. It is unchanged.');
    expect(events().single.rewrite, RewriteFailureKind.tooLong);
    expect(container.read(restyleNoticeProvider)?.message, 'This note is too long for a short summary. It is unchanged.');
  });

  test('a new message keeps the stored label #S-01 and is read as #N-01 (TASK-163)', () async {
    final actions = await start([_note('c1', '#S-01')]);
    await actions.applyStyle('c1', 'journal');

    actions.rewriteFinished('c1', 'journal', noValidReply);

    expect(events().single.label, '#S-01', reason: 'nothing that is kept holds the reading form');
    expect(describeNotice(events().single), startsWith('#N-01 '));
    expect(container.read(synthesisRepositoryProvider).single.sequenceNumber, '#S-01', reason: 'the note keeps its stored label');
  });

  test('one message per note: a second failure replaces the first, another note has its own', () async {
    final actions = await start([_note('c1', '#S-01'), _note('c2', '#S-02')]);
    await actions.applyStyle('c1', 'journal');
    actions.rewriteFinished('c1', 'journal', noValidReply);
    await actions.applyStyle('c2', 'journal');
    actions.rewriteFinished('c2', 'journal', noValidReply);
    await actions.applyStyle('c1', 'concise');
    actions.rewriteFinished('c1', 'concise', noValidReply);

    expect(events().map((e) => e.id), ['rewrite:c2', 'rewrite:c1']);
    expect(describeNotice(events().last), '#N-01 could not be rewritten as Short summary. It is unchanged.');
  });

  test('a rewrite of a note that no longer exists leaves no message', () async {
    final actions = await start([_note('c1', '#S-01')]);

    actions.rewriteFinished('gone', 'journal', noValidReply);

    expect(events(), isEmpty);
  });

  test('Original words (written at once, no model) counts as a rewrite that was written', () async {
    final actions = await start([_note('c1', '#S-01')]);
    await actions.applyStyle('c1', 'journal');
    actions.rewriteFinished('c1', 'journal', noValidReply);
    expect(events(), hasLength(1));

    await actions.applyStyle('c1', originalWordsStyleId);

    expect(events(), isEmpty);
  });

  test('editing the note by hand removes the message: the note is no longer unchanged', () async {
    final actions = await start([_note('c1', '#S-01')]);
    await actions.applyStyle('c1', 'journal');
    actions.rewriteFinished('c1', 'journal', noValidReply);

    await actions.editNoteText('c1', 'My own words.');

    expect(events(), isEmpty);
  });

  test('a message is stored: it is there after a restart', () async {
    final actions = await start([_note('c1', '#S-01')]);
    await actions.applyStyle('c1', 'journal');
    actions.rewriteFinished('c1', 'journal', noValidReply);
    await container.read(noticeLogProvider.notifier).written;

    final again = ProviderContainer(overrides: [
      noticeLogStoreProvider.overrideWithValue(store),
      appLoggerProvider.overrideWithValue(_QuietLogger()),
    ]);
    addTearDown(again.dispose);
    await again.read(noticeLogProvider.notifier).ready;

    expect(again.read(noticeLogProvider).events.single.id, 'rewrite:c1');
  });
}

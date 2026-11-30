import 'package:eudaemonia/features/capture/thought_recording_player.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:flutter_test/flutter_test.dart';

/// A recording can be gone although the thought still names it (a restore from a Google backup
/// carries no recordings): Play then forgets the path instead of doing nothing.
void main() {
  late NotesRepository notes;
  late List<String> toggled;

  setUp(() {
    notes = NotesRepository();
    toggled = [];
  });

  ThoughtRecordingPlayer player({required bool exists}) => ThoughtRecordingPlayer(
        notes: notes,
        togglePlayback: (path) async => toggled.add(path),
        exists: (_) async => exists,
      );

  Future<Note> thought({String? audio}) async {
    final n = Note(correctedText: 'Call the bank', createdAt: DateTime(2026, 11, 28, 9), state: ThoughtState.processed)
      ..originalAudioPath = audio;
    await notes.saveNote(n);
    return n;
  }

  test('a recording that is on the phone is played and its path is kept', () async {
    final n = await thought(audio: '/docs/recording_1.wav');
    expect(await player(exists: true).toggle(n), isTrue);
    expect(toggled, ['/docs/recording_1.wav']);
    expect((await notes.getNoteById(n.id))!.originalAudioPath, '/docs/recording_1.wav');
  });

  test('a recording that is gone is not played and the thought forgets its path; the text stays', () async {
    final n = await thought(audio: '/docs/recording_1.wav');
    expect(await player(exists: false).toggle(n), isFalse);
    expect(toggled, isEmpty);
    final stored = (await notes.getNoteById(n.id))!;
    expect(stored.originalAudioPath, isNull);
    expect(stored.correctedText, 'Call the bank');
  });

  test('a thought without a recording plays nothing and changes nothing', () async {
    final n = await thought();
    expect(await player(exists: true).toggle(n), isFalse);
    expect(toggled, isEmpty);
  });
}

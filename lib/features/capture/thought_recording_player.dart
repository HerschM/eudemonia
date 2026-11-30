import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/features/notes/audio_playback_controller.dart';
import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';

/// Plays or pauses the recording of a stored thought, and notices when the file is gone.
///
/// A recording can be missing although the thought still names it: a restore from a Google backup
/// brings the thoughts back without their recordings (`res/xml/data_extraction_rules.xml`), or the
/// file was removed outside the app. Such a thought forgets its path, so its card shows the
/// "recording no longer kept" marker instead of a play button that does nothing.
class ThoughtRecordingPlayer {
  final NotesRepository _notes;
  final Future<void> Function(String path) _togglePlayback;
  final Future<bool> Function(String path) _exists;

  ThoughtRecordingPlayer({
    required this._notes,
    required this._togglePlayback,
    Future<bool> Function(String path)? exists,
  }) : _exists = exists ?? _fileExists;

  static Future<bool> _fileExists(String path) async {
    try {
      return await File(path).exists();
    } catch (_) {
      // Unknown is not "gone": the path is kept and playback decides.
      return true;
    }
  }

  /// True when playback was toggled; false when the recording is no longer on the phone (its
  /// path is then forgotten) or the thought has none.
  Future<bool> toggle(Note note) async {
    final path = note.originalAudioPath;
    if (path == null || path.isEmpty) return false;
    if (!await _exists(path)) {
      await _notes.clearAudioPath(note.id);
      return false;
    }
    await _togglePlayback(path);
    return true;
  }
}

final thoughtRecordingPlayerProvider = Provider<ThoughtRecordingPlayer>((ref) {
  return ThoughtRecordingPlayer(
    notes: ref.watch(notesRepositoryProvider),
    togglePlayback: (path) => ref.read(audioPlaybackControllerProvider.notifier).togglePlayback(path),
  );
});

import 'dart:async';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:eudaemonia/core/logger/app_logger.dart';
import 'package:eudaemonia/features/capture/written_note_capture.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';

/// Saves the notes typed in the native compose window (the pen of the notification and of the
/// widget) as written thoughts.
///
/// Native writes each note to `<createdAtMs>.txt` in [inboxDirectoryName] under the documents
/// directory (a `.txt.part` until it is whole) and never touches it again; this class saves it
/// through [WrittenNoteCapture] with the time it was typed, then deletes the file.
///
/// Crash-safe and idempotent: a file whose written thought already exists (the app died between
/// saving and deleting) is only deleted. An empty file is deleted. A file that cannot be read is
/// logged and left for the next run; the others are still saved. Runs are serialised, so a
/// native event, a startup scan and a return to the foreground never save the same note twice.
class WrittenNoteInboxIngestor {
  /// Also named in `android/.../WrittenNoteInbox.kt`; a sibling of the audio inbox.
  static const String inboxDirectoryName = 'written_note_inbox';

  static final RegExp _committedName = RegExp(r'^(\d+)\.txt$');

  final WrittenNoteCapture _capture;
  final NotesRepository _notes;
  final Future<Directory> Function() _documentsDirectory;
  final AppLogger? _logger;

  Future<void> _tail = Future.value();

  WrittenNoteInboxIngestor({
    required this._capture,
    required this._notes,
    Future<Directory> Function()? documentsDirectory,
    this._logger,
  }) : _documentsDirectory = documentsDirectory ?? getApplicationDocumentsDirectory;

  /// Saves every note waiting in the inbox, oldest first. Never throws.
  Future<void> ingestPending() {
    final run = _tail.then((_) => _ingestAll());
    _tail = run.then<void>((_) {}, onError: (Object _) {});
    return run;
  }

  Future<void> _ingestAll() async {
    final List<(File, int)> waiting;
    final Set<int> alreadySaved;
    try {
      waiting = await _listWaiting();
      if (waiting.isEmpty) return;
      // The instants of the written thoughts already stored, read once per run.
      alreadySaved = {
        for (final note in await _notes.getAllNotes())
          if (note.isWritten && note.createdAt != null) note.createdAt!.millisecondsSinceEpoch,
      };
    } catch (e, stack) {
      _logger?.error('[WrittenNoteInbox] Unable to read the written-note inbox', error: e, stackTrace: stack);
      return;
    }

    for (final (file, createdAtMs) in waiting) {
      try {
        final text = await file.readAsString();
        if (text.trim().isNotEmpty && !alreadySaved.contains(createdAtMs)) {
          await _capture.save(text, createdAt: DateTime.fromMillisecondsSinceEpoch(createdAtMs));
        }
        await file.delete();
      } catch (e, stack) {
        _logger?.error('[WrittenNoteInbox] Skipped ${file.path}', error: e, stackTrace: stack);
      }
    }
  }

  /// The committed notes in the inbox, oldest first; parts and other files are left alone.
  Future<List<(File, int)>> _listWaiting() async {
    final documents = await _documentsDirectory();
    final inbox = Directory('${documents.path}/$inboxDirectoryName');
    if (!await inbox.exists()) return const [];
    final waiting = <(File, int)>[];
    await for (final entity in inbox.list(followLinks: false)) {
      if (entity is! File) continue;
      final match = _committedName.firstMatch(entity.uri.pathSegments.last);
      final createdAtMs = match == null ? null : int.tryParse(match.group(1)!);
      if (createdAtMs != null) waiting.add((entity, createdAtMs));
    }
    waiting.sort((a, b) => a.$2.compareTo(b.$2));
    return waiting;
  }
}

final writtenNoteInboxIngestorProvider = Provider<WrittenNoteInboxIngestor>((ref) {
  return WrittenNoteInboxIngestor(
    capture: ref.watch(writtenNoteCaptureProvider),
    notes: ref.watch(notesRepositoryProvider),
    logger: ref.watch(appLoggerProvider),
  );
});

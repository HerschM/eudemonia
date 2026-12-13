import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eudaemonia/core/logger/app_logger.dart';
import 'package:eudaemonia/features/synthesis/data/journal_default_flag_store.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_hierarchy.dart';
import 'package:eudaemonia/features/synthesis/domain/note_style.dart';

/// Outcome of a folder change, for the UI to show. Anything but [done] changed nothing.
enum FolderChange {
  done,
  nameEmpty,
  nameTooLong,
  nameInvalid,
  nameTaken,
  tooManyFolders,
  descriptionTooLong,
  notFound,

  /// [uncategorizedFolderName] cannot be renamed, have its description edited or be removed.
  protectedFolder,

  /// The id is not a style a folder can default to (see [isFolderDefaultStyle]).
  styleUnknown,

  /// The folder to put this one inside does not exist.
  parentNotFound,

  /// The folder to put this one inside is itself inside a folder: there is no third level.
  parentIsChild,

  /// [uncategorizedFolderName] holds no folders.
  parentProtected,

  /// A folder cannot be inside itself.
  parentIsSelf,

  /// The folder holds folders, so it stays at the top level: there is no third level.
  hasChildren,
}

/// Every folder counts, at either level, [uncategorizedFolderName] included.
const int maxFolderCount = 24;
const int maxFolderNameLength = 24;

/// Room for the Work description with the person's own line in it (see [workDescriptionWith]): 287
/// characters with a line of [maxWorkLineLength]. User decision 2026-12-09, FR11.41; it was 200.
const int maxFolderDescriptionLength = 300;

/// Durable storage for the user's folder list.
abstract class FolderStore {
  Future<List<FolderDefinition>?> load();
  Future<void> save(List<FolderDefinition> folders);
}

class SharedPreferencesFolderStore implements FolderStore {
  static const _key = 'synthesis.folders';

  @override
  Future<List<FolderDefinition>?> load() async {
    final raw = (await SharedPreferences.getInstance()).getString(_key);
    if (raw == null) return null;
    return [
      for (final entry in jsonDecode(raw) as List)
        if (entry is Map && entry['name'] is String)
          FolderDefinition(
            name: entry['name'] as String,
            description: entry['description'] is String ? entry['description'] as String : '',
            // Missing in folders saved before default styles; an unknown id reads as organised.
            defaultStyleId: entry['defaultStyleId'] is String && isFolderDefaultStyle(entry['defaultStyleId'] as String)
                ? entry['defaultStyleId'] as String
                : defaultNoteStyleId,
            // Missing in folders saved before the second level, and for every top-level folder.
            parent: entry['parent'] is String ? entry['parent'] as String : null,
          ),
    ];
  }

  @override
  Future<void> save(List<FolderDefinition> folders) async {
    final raw = jsonEncode([
      for (final f in folders)
        {
          'name': f.name,
          'description': f.description,
          'defaultStyleId': f.defaultStyleId,
          if (f.parent != null) 'parent': f.parent,
        },
    ]);
    await (await SharedPreferences.getInstance()).setString(_key, raw);
  }
}

final folderStoreProvider = Provider<FolderStore>((ref) => SharedPreferencesFolderStore());

final FolderDefinition _uncategorized = defaultFolders.firstWhere((f) => f.name == uncategorizedFolderName);

/// The description the default Work folder starts with.
final String _starterWorkDescription = defaultFolders.firstWhere((f) => f.name == workFolderName).description;

/// Whether [FolderSettingsNotifier.describeWork] would keep a line in [folders]: there is a top-level Work
/// folder and its description is still the one the app starts with (a description of the user's own is
/// never replaced). The tour of the tips shows its field for the line only then (user decision 2026-12-13).
bool workTakesALine(List<FolderDefinition> folders) => folders
    .any((f) => f.name == workFolderName && f.parent == null && f.description == _starterWorkDescription);

/// The style the default Journal folder starts with (user decision 2026-12-07, `Journal`).
final String _journalDefaultStyle = defaultFolders.firstWhere((f) => f.name == journalFolderName).defaultStyleId;

/// The folders Synthesis files thoughts under, edited by the user and persisted. Starts with
/// [defaultFolders] and loads the stored list asynchronously; every change waits for [loaded].
/// [uncategorizedFolderName] always exists and is always last; only its default style can change.
///
/// There are two levels: a folder may be inside a top-level folder ([FolderDefinition.parent]),
/// and a folder that is inside another holds none. The folders inside a folder are listed directly
/// after it, in the order they were put there. Names are unique across both levels, and so are the
/// labels the language model sees ([folderModelLabel]). [uncategorizedFolderName] is at the top
/// level and holds no folders.
class FolderSettingsNotifier extends Notifier<List<FolderDefinition>> {
  Future<void> _loaded = Future.value();

  @override
  List<FolderDefinition> build() {
    _loaded = _load();
    return defaultFolders;
  }

  /// Completes once the stored folders (if any) are in [state].
  Future<void> get loaded => _loaded;

  Future<void> _load() async {
    try {
      final store = ref.read(folderStoreProvider);
      final stored = await _withJournalSwitched(store, await store.load());
      if (stored != null) state = _normalized(stored);
    } catch (e) {
      ref.read(appLoggerProvider).warning('[Synthesis] Could not load folders; using defaults: $e');
    }
  }

  /// Once per install (user decision 2026-12-07, `Journal`: "let's switch and make journal entry as
  /// default for journal folder"): a stored top-level folder named exactly [journalFolderName]
  /// whose style is organised becomes the style of the default Journal folder (journal entry), and
  /// the stored list is saved with that change alone. A folder of that name inside another folder
  /// is the user's own and is not the default Journal folder: it is left as it is. The user can
  /// change it back; the flag keeps it from being switched again. Notes already in the folder are
  /// not rewritten (a folder's default is for new notes). A list that was never stored needs
  /// nothing: it starts with the defaults. When the flag or the store cannot be used the list loads
  /// as it is and the switch is tried at the next launch.
  Future<List<FolderDefinition>?> _withJournalSwitched(FolderStore store, List<FolderDefinition>? stored) async {
    try {
      final flag = ref.read(journalDefaultFlagStoreProvider);
      if (await flag.isJournalSwitched()) return stored;
      var next = stored;
      if (stored != null) {
        final switched = [
          for (final f in stored)
            if (f.name == journalFolderName && f.parent == null && f.defaultStyleId == defaultNoteStyleId)
              f.copyWith(defaultStyleId: _journalDefaultStyle)
            else
              f,
        ];
        if (switched.indexed.any((e) => !identical(e.$2, stored[e.$1]))) {
          await store.save(switched);
          next = switched;
          ref.read(appLoggerProvider).info('[Synthesis] Switched the $journalFolderName folder to its default style.');
        }
      }
      await flag.markJournalSwitched();
      return next;
    } catch (e) {
      ref.read(appLoggerProvider).warning('[Synthesis] Could not switch the $journalFolderName folder\'s style: $e');
      return stored;
    }
  }

  /// A stored list as a valid one: invalid or repeated names dropped, at most [maxFolderCount]
  /// folders, the two levels as [_arranged] makes them, Uncategorized last with its fixed
  /// description and its stored style, every unknown style read as organised.
  static List<FolderDefinition> _normalized(List<FolderDefinition> stored) {
    final out = <FolderDefinition>[];
    var uncategorized = _uncategorized;
    for (final f in stored) {
      final name = _cleanName(f.name);
      final style = _knownStyle(f.defaultStyleId);
      if (name == uncategorizedFolderName) uncategorized = _uncategorized.copyWith(defaultStyleId: style);
      if (out.length >= maxFolderCount - 1 || _nameProblem(name) != null) continue;
      if (_isTaken([...out, _uncategorized], name)) continue;
      out.add(FolderDefinition(
          name: name, description: _describe(name, f.description), defaultStyleId: style, parent: f.parent));
    }
    return [..._arranged(out), uncategorized];
  }

  /// [body] (every folder but Uncategorized, its names valid and unique) with the rules of the two
  /// levels applied. A folder keeps its parent only when that names another folder of [body] which
  /// itself names none, so there is no third level; a parent that is missing, is the folder itself
  /// or is Uncategorized leaves the folder at the top level. A folder inside another whose label
  /// ([folderModelLabel]) another folder already has becomes top level. The folders inside a
  /// folder follow it, in the order given; top-level folders keep their order. A valid list comes
  /// back as it is.
  static List<FolderDefinition> _arranged(List<FolderDefinition> body) {
    final byName = {for (final f in body) f.name: f};
    bool namesParent(FolderDefinition f) => f.parent != null && f.parent != f.name && byName.containsKey(f.parent);
    var folders = [
      for (final f in body)
        if (f.parent == null || (namesParent(f) && !namesParent(byName[f.parent]!))) f else f.withParent(null),
    ];
    while (true) {
      final labels = {
        for (final f in folders)
          if (f.parent == null) f.name.toLowerCase(),
      };
      final repeated =
          folders.where((f) => f.parent != null && !labels.add(folderModelLabel(f).toLowerCase())).firstOrNull;
      if (repeated == null) break;
      folders = [for (final f in folders) identical(f, repeated) ? f.withParent(null) : f];
    }
    return [
      for (final top in folders)
        if (top.parent == null) ...[top, ...folders.where((f) => f.parent == top.name)],
    ];
  }

  static String _knownStyle(String id) => isFolderDefaultStyle(id) ? id : defaultNoteStyleId;

  /// Every folder but [uncategorizedFolderName], which is always last.
  List<FolderDefinition> get _body => state.sublist(0, state.length - 1);

  /// Adds a folder: at the top level before [uncategorizedFolderName] or, with [parent], inside
  /// that top-level folder, after the folders already in it.
  Future<FolderChange> add(String name, String description,
      {String defaultStyleId = defaultNoteStyleId, String? parent}) async {
    await _loaded;
    final clean = _cleanName(name);
    final problem = _nameProblem(clean) ?? _descriptionProblem(description);
    if (problem != null) return problem;
    if (!isFolderDefaultStyle(defaultStyleId)) return FolderChange.styleUnknown;
    final parentProblem = parent == null ? null : _parentProblem(parent);
    if (parentProblem != null) return parentProblem;
    final added = FolderDefinition(
        name: clean, description: _describe(clean, description), defaultStyleId: defaultStyleId, parent: parent);
    if (_isTaken(state, clean) || _hasRepeatedLabel([...state, added])) return FolderChange.nameTaken;
    if (state.length >= maxFolderCount) return FolderChange.tooManyFolders;
    await _save([..._arranged([..._body, added]), state.last]);
    return FolderChange.done;
  }

  /// Puts folder [name] inside the top-level folder [parent], after the folders already in it, or,
  /// with [parent] null, back at the top level, right after the folders of the one it was in. Its
  /// sessions stay in it. A folder that holds folders stays at the top level.
  Future<FolderChange> setParent(String name, String? parent) async {
    await _loaded;
    final problem = _editProblem(name);
    if (problem != null) return problem;
    final folder = state.firstWhere((f) => f.name == name);
    if (folder.parent == parent) return FolderChange.done;
    if (parent != null) {
      if (parent == name) return FolderChange.parentIsSelf;
      final parentProblem = _parentProblem(parent);
      if (parentProblem != null) return parentProblem;
      if (state.any((f) => f.parent == name)) return FolderChange.hasChildren;
    }
    final moved = folder.withParent(parent);
    // Into a folder it goes last; out of one it keeps its place, which [_arranged] puts after that folder's others.
    final body = parent == null
        ? [for (final f in _body) f.name == name ? moved : f]
        : [for (final f in _body) if (f.name != name) f, moved];
    if (_hasRepeatedLabel(body)) return FolderChange.nameTaken;
    await _save([..._arranged(body), state.last]);
    return FolderChange.done;
  }

  Future<FolderChange> updateDescription(String name, String description) async {
    await _loaded;
    final problem = _editProblem(name) ?? _descriptionProblem(description);
    if (problem != null) return problem;
    await _save([
      for (final f in state)
        if (f.name == name) f.copyWith(description: _describe(name, description)) else f,
    ]);
    return FolderChange.done;
  }

  /// Puts the person's [line] about what they do into the description of the top-level folder named
  /// [workFolderName] (FR11.41, user decision 2026-12-09, `fold-start`; measured in the lab, the
  /// filing of thoughts goes from 70 % to 78 to 83 % right with the line there). The line is cleaned
  /// first ([cleanWorkLine]). Only the starter text of [defaultFolders] is replaced, by
  /// [workDescriptionWith]: a description the user wrote is theirs and is left alone, and so is a
  /// folder named Work inside another folder. [FolderChange.done] when it was replaced and also when
  /// there was nothing to do (an empty line, a description of the user's own: as `setParent` does
  /// for a folder already where it is asked to go); [FolderChange.notFound] when there is no
  /// top-level Work folder.
  Future<FolderChange> describeWork(String line) async {
    final clean = cleanWorkLine(line);
    if (clean.isEmpty) return FolderChange.done;
    await _loaded;
    final work = state.where((f) => f.name == workFolderName && f.parent == null).firstOrNull;
    if (work == null) return FolderChange.notFound;
    if (work.description != _starterWorkDescription) return FolderChange.done;
    await _save([
      for (final f in state)
        if (identical(f, work)) f.copyWith(description: workDescriptionWith(clean)) else f,
    ]);
    return FolderChange.done;
  }

  /// Sets the style new notes in folder [name] are written in, and notes moved into it are
  /// rewritten in: a style of [noteStyles] or Original words (see [isFolderDefaultStyle]). Allowed
  /// for every folder, [uncategorizedFolderName] included. Notes already in the folder keep their
  /// style.
  Future<FolderChange> updateDefaultStyle(String name, String styleId) async {
    await _loaded;
    if (!isFolderDefaultStyle(styleId)) return FolderChange.styleUnknown;
    if (!state.any((f) => f.name == name)) return FolderChange.notFound;
    await _save([
      for (final f in state)
        if (f.name == name) f.copyWith(defaultStyleId: styleId) else f,
    ]);
    return FolderChange.done;
  }

  /// Renames a folder and files every session under it under the new name. The folders inside it
  /// stay inside it.
  Future<FolderChange> rename(String oldName, String newName) async {
    await _loaded;
    final clean = _cleanName(newName);
    final problem = _editProblem(oldName) ?? _nameProblem(clean);
    if (problem != null) return problem;
    if (_isTaken(state.where((f) => f.name != oldName), clean)) return FolderChange.nameTaken;
    if (clean == oldName) return FolderChange.done;
    final renamed = [
      for (final f in state)
        if (f.name == oldName) f.copyWith(name: clean) else if (f.parent == oldName) f.withParent(clean) else f,
    ];
    if (_hasRepeatedLabel(renamed)) return FolderChange.nameTaken;
    final sessions = ref.read(synthesisRepositoryProvider.notifier);
    await sessions.hydrated;
    await _save(renamed);
    sessions.renameFolder(oldName, clean);
    return FolderChange.done;
  }

  /// Removes a folder; its sessions move to [uncategorizedFolderName]. The folders inside it
  /// become top-level folders in its place and keep their sessions.
  Future<FolderChange> remove(String name) async {
    await _loaded;
    final problem = _editProblem(name);
    if (problem != null) return problem;
    final sessions = ref.read(synthesisRepositoryProvider.notifier);
    await sessions.hydrated;
    await _save([
      ..._arranged([
        for (final f in _body)
          if (f.name != name) f.parent == name ? f.withParent(null) : f,
      ]),
      state.last,
    ]);
    sessions.moveFolderSessions(name, uncategorizedFolderName);
    return FolderChange.done;
  }

  /// Why folder [name] cannot be changed, or null when it can.
  FolderChange? _editProblem(String name) {
    if (name == uncategorizedFolderName) return FolderChange.protectedFolder;
    return state.any((f) => f.name == name) ? null : FolderChange.notFound;
  }

  /// Why a folder cannot be put inside [parent], or null when it can: only a top-level folder
  /// other than [uncategorizedFolderName] holds folders.
  FolderChange? _parentProblem(String parent) {
    if (parent == uncategorizedFolderName) return FolderChange.parentProtected;
    final target = state.where((f) => f.name == parent).firstOrNull;
    if (target == null) return FolderChange.parentNotFound;
    return target.parent == null ? null : FolderChange.parentIsChild;
  }

  Future<void> _save(List<FolderDefinition> next) async {
    state = List.unmodifiable(next);
    try {
      await ref.read(folderStoreProvider).save(next);
    } catch (e) {
      ref.read(appLoggerProvider).warning('[Synthesis] Could not save folders: $e');
    }
  }

  /// Trimmed, with runs of whitespace (including line breaks) as one space.
  static String _cleanName(String name) => name.trim().replaceAll(RegExp(r'\s+'), ' ');

  static FolderChange? _nameProblem(String name) {
    if (name.isEmpty) return FolderChange.nameEmpty;
    if (name.length > maxFolderNameLength) return FolderChange.nameTooLong;
    // A name is one line of the prompt and one literal of the reply grammar.
    if (name.runes.any((r) => r < 0x20 || r == 0x7F)) return FolderChange.nameInvalid;
    return null;
  }

  static FolderChange? _descriptionProblem(String description) =>
      _cleanDescription(description).length > maxFolderDescriptionLength ? FolderChange.descriptionTooLong : null;

  static String _cleanDescription(String description) => description.trim().replaceAll(RegExp(r'\s+'), ' ');

  static String _describe(String name, String description) {
    final clean = _cleanDescription(description);
    return clean.isEmpty ? 'Thoughts about $name.' : clean;
  }

  static bool _isTaken(Iterable<FolderDefinition> folders, String name) =>
      folders.any((f) => f.name.toLowerCase() == name.toLowerCase());

  /// Whether two of [folders] would be shown to the language model under the same label, ignoring
  /// case (a top-level `A / B` beside `B` inside `A`).
  static bool _hasRepeatedLabel(Iterable<FolderDefinition> folders) {
    final seen = <String>{};
    return folders.any((f) => !seen.add(folderModelLabel(f).toLowerCase()));
  }
}

final foldersProvider =
    NotifierProvider<FolderSettingsNotifier, List<FolderDefinition>>(FolderSettingsNotifier.new);

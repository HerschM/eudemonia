import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eudaemonia/core/logger/app_logger.dart';
import 'package:eudaemonia/features/hints/domain/dismissed_hints.dart';
import 'package:eudaemonia/features/hints/domain/existing_install.dart';
import 'package:eudaemonia/features/hints/domain/hint.dart';
import 'package:eudaemonia/features/notes/data/notes_repository.dart';
import 'package:eudaemonia/features/synthesis/data/synthesis_repository.dart';

/// Durable storage for the hints the user has dismissed.
abstract class DismissedHintsStore {
  /// The dismissed hints; null when nothing was ever stored (a fresh install, or one from before the
  /// hints), an empty set when an empty list was. Throws when the storage cannot be read.
  Future<Set<Hint>?> load();
  Future<void> save(Set<Hint> hints);
}

/// Keeps the dismissed hints in the phone's shared preferences: one list of their ids under one key.
class SharedPreferencesDismissedHintsStore implements DismissedHintsStore {
  static const key = 'hints.dismissed';

  @override
  Future<Set<Hint>?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final List<String>? ids;
    try {
      ids = prefs.getStringList(key);
    } catch (_) {
      // Something else than a list of text is stored there: it says nothing about any hint.
      return {};
    }
    if (ids == null) return null;
    return {for (final id in ids) ?Hint.fromId(id)};
  }

  @override
  Future<void> save(Set<Hint> hints) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(key, [for (final h in Hint.values) if (hints.contains(h)) h.id]);
  }
}

final dismissedHintsStoreProvider = Provider<DismissedHintsStore>((ref) => SharedPreferencesDismissedHintsStore());

/// What the phone holds that tells an install from before the hints from a fresh one.
class InstallContents {
  final bool hasThoughts;
  final bool hasNotes;

  const InstallContents({required this.hasThoughts, required this.hasNotes});
}

/// Reads [InstallContents]: any stored thought, and any note once the stored notes have been loaded.
/// Used once, the first time the dismissed hints are read and none was ever stored.
final installContentsReaderProvider = Provider<Future<InstallContents> Function()>((ref) {
  return () async {
    final thoughts = await ref.read(notesRepositoryProvider).getAllNotes();
    final sessions = ref.read(synthesisRepositoryProvider.notifier);
    await sessions.hydrated;
    return InstallContents(hasThoughts: thoughts.isNotEmpty, hasNotes: ref.read(synthesisRepositoryProvider).isNotEmpty);
  };
});

/// Which hints the user has dismissed. A dismissed hint is never shown again; the Tips screen in
/// Settings lists them all and does not reset this.
class DismissedHintsNotifier extends Notifier<DismissedHints> {
  bool _changedBeforeLoad = false;

  @override
  DismissedHints build() {
    unawaited(_load());
    return const DismissedHints();
  }

  Future<void> _load() async {
    try {
      final store = ref.read(dismissedHintsStoreProvider);
      final stored = await store.load() ?? await _firstRead(store);
      if (!ref.mounted) return;
      state = DismissedHints(loaded: true, dismissed: {...stored, if (_changedBeforeLoad) ...state.dismissed});
    } catch (e) {
      if (!ref.mounted) return;
      ref.read(appLoggerProvider).warning('[Hints] Could not load the dismissed hints; showing none: $e');
      // Unreadable storage must not bring every hint back on every start.
      state = DismissedHints.all();
    }
  }

  /// The first time the store is read and nothing was ever stored: an install from before the hints
  /// holds thoughts and notes, and the hints whose moment has long passed are stored as dismissed
  /// ([hintsAlreadyMet]); a fresh install holds nothing and stores an empty list, so a later start is not
  /// taken for the first. When the phone cannot be asked, nothing is dismissed and nothing is stored: the
  /// next start asks again.
  Future<Set<Hint>> _firstRead(DismissedHintsStore store) async {
    final Set<Hint> met;
    try {
      final holds = await ref.read(installContentsReaderProvider)();
      met = hintsAlreadyMet(hasThoughts: holds.hasThoughts, hasNotes: holds.hasNotes);
    } catch (e) {
      if (ref.mounted) ref.read(appLoggerProvider).warning('[Hints] Could not tell an old install from a new one: $e');
      return {};
    }
    try {
      await store.save(met);
    } catch (e) {
      if (ref.mounted) ref.read(appLoggerProvider).warning('[Hints] Could not save the hints already met: $e');
    }
    return met;
  }

  /// Dismisses [hint] for good.
  void dismiss(Hint hint) {
    if (state.contains(hint)) return;
    _changedBeforeLoad = true;
    state = state.copyWith(dismissed: {...state.dismissed, hint});
    unawaited(_save(state.dismissed));
  }

  Future<void> _save(Set<Hint> hints) async {
    try {
      await ref.read(dismissedHintsStoreProvider).save(hints);
    } catch (e) {
      if (!ref.mounted) return;
      ref.read(appLoggerProvider).warning('[Hints] Could not save the dismissed hints: $e');
    }
  }
}

final dismissedHintsProvider = NotifierProvider<DismissedHintsNotifier, DismissedHints>(DismissedHintsNotifier.new);

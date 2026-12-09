import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eudaemonia/core/database/app_database.dart';

/// Whether the stored `Journal` folder was already switched from Organised to Journal entry (user
/// decision 2026-12-07, `Journal`: "let's switch and make journal entry as default for journal
/// folder"). The switch runs once, at the update; a user who then sets the folder back to
/// Organised is not switched again.
abstract class JournalDefaultFlagStore {
  Future<bool> isJournalSwitched();
  Future<void> markJournalSwitched();
}

class SharedPreferencesJournalDefaultFlagStore implements JournalDefaultFlagStore {
  static const _key = 'synthesis.journalDefaultSwitched';

  @override
  Future<bool> isJournalSwitched() async => (await SharedPreferences.getInstance()).getBool(_key) ?? false;

  @override
  Future<void> markJournalSwitched() async => (await SharedPreferences.getInstance()).setBool(_key, true);
}

class InMemoryJournalDefaultFlagStore implements JournalDefaultFlagStore {
  bool _done;

  InMemoryJournalDefaultFlagStore({this._done = false});

  @override
  Future<bool> isJournalSwitched() async => _done;

  @override
  Future<void> markJournalSwitched() async => _done = true;
}

/// Without a database (isolated tests) no folder list can date from before the switch, so the flag
/// starts set, as with the other one-time changes of stored data.
final journalDefaultFlagStoreProvider = Provider<JournalDefaultFlagStore>((ref) {
  return ref.watch(appDatabaseProvider) == null
      ? InMemoryJournalDefaultFlagStore(done: true)
      : SharedPreferencesJournalDefaultFlagStore();
});

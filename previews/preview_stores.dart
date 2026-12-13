import 'package:eudaemonia/features/capture/recording_retention_settings.dart';
import 'package:eudaemonia/features/feedback/application/feedback_ask_store.dart';
import 'package:eudaemonia/features/hints/application/hint_store.dart';
import 'package:eudaemonia/features/hints/domain/hint.dart';
import 'package:eudaemonia/features/introduction/application/introduction_settings.dart';
import 'package:eudaemonia/features/models/application/model_settings.dart';
import 'package:eudaemonia/features/notices/application/notice_log.dart';
import 'package:eudaemonia/features/notices/application/notice_log_store.dart';
import 'package:eudaemonia/features/notices/domain/app_notice.dart';
import 'package:eudaemonia/features/settings/android_backup_settings.dart';
import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_settings.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/presentation/notes_view_prefs.dart';

/// In-memory stand-ins for the production settings stores. The production notifiers run on them
/// unchanged: a choice made in the preview is kept until the preview entry is left, and nothing is
/// ever written to shared preferences.

/// Folder storage: the production folder list and editor run on it (`folderStoreProvider`).
class PreviewFolderStore implements FolderStore {
  List<FolderDefinition> _stored;

  PreviewFolderStore(List<FolderDefinition> initial) : _stored = List.of(initial);

  @override
  Future<List<FolderDefinition>?> load() async => _stored;

  @override
  Future<void> save(List<FolderDefinition> folders) async => _stored = List.of(folders);
}

class PreviewModelSettingsStore implements ModelSettingsStore {
  ModelSettings _stored;

  PreviewModelSettingsStore(this._stored);

  @override
  Future<ModelSettings> load() async => _stored.copyWith(loaded: true);

  @override
  Future<void> save(ModelSettings settings) async => _stored = settings;
}

class PreviewIntroductionSettingsStore implements IntroductionSettingsStore {
  IntroductionSettings _stored;

  PreviewIntroductionSettingsStore({required bool seen}) : _stored = IntroductionSettings(seen: seen, loaded: true);

  @override
  Future<IntroductionSettings> load() async => _stored;

  @override
  Future<void> save(IntroductionSettings settings) async => _stored = settings;
}

class PreviewSynthesisSettingsStore implements SynthesisSettingsStore {
  SynthesisSettings? _stored;

  @override
  Future<SynthesisSettings?> load() async => _stored;

  @override
  Future<void> save(SynthesisSettings settings) async => _stored = settings;
}

class PreviewNotesViewPrefsStore implements NotesViewPrefsStore {
  NotesViewPrefs? _stored;

  @override
  Future<NotesViewPrefs?> load() async => _stored;

  @override
  Future<void> save(NotesViewPrefs prefs) async => _stored = prefs;
}

/// The notice log (Round 8, decision 5): the messages of a rewrite and of a run that failed, kept in
/// memory and starting with [events], so that the status chip shows its red dot and the sheet its
/// Messages at once.
class PreviewNoticeLogStore implements NoticeLogStore {
  String? _stored;

  PreviewNoticeLogStore([List<AppNotice> events = const []])
      : _stored = events.isEmpty ? null : NoticeLogState(events: events).encode();

  @override
  Future<String?> load() async => _stored;

  @override
  Future<void> save(String json) async => _stored = json;
}

/// The hints the user has dismissed (Round 8, decision 10), in memory: every hint dismissed, so that
/// the app of the previews is the app of a user who has seen them all, or none, for the entry that
/// shows them one after the other.
class PreviewDismissedHintsStore implements DismissedHintsStore {
  Set<Hint> _stored;

  PreviewDismissedHintsStore({required bool dismissedAll}) : _stored = dismissedAll ? {...Hint.values} : {};

  @override
  Future<Set<Hint>> load() async => {..._stored};

  @override
  Future<void> save(Set<Hint> hints) async => _stored = {...hints};
}

/// Whether the card that asks for feedback (TASK-161) has been answered, in memory: answered in every entry
/// but the one that shows the card, so that no other entry changes.
class PreviewFeedbackAskStore implements FeedbackAskStore {
  bool _answered;

  PreviewFeedbackAskStore({required this._answered});

  @override
  Future<bool> loadAnswered() async => _answered;

  @override
  Future<void> saveAnswered() async => _answered = true;
}

class PreviewAndroidBackupStore implements AndroidBackupStore {
  bool? _stored;

  @override
  Future<bool?> load() async => _stored;

  @override
  Future<void> save(bool enabled) async => _stored = enabled;
}

class PreviewRecordingRetentionStore implements RecordingRetentionStore {
  RecordingRetention? _stored;

  @override
  Future<RecordingRetention?> load() async => _stored;

  @override
  Future<void> save(RecordingRetention value) async => _stored = value;
}

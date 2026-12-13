import 'package:eudaemonia/features/hints/application/hint_store.dart';
import 'package:eudaemonia/features/hints/domain/hint.dart';
import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_settings.dart';

/// The dismissed hints in memory, so a screen test never touches shared preferences. Starts with
/// [dismissed] (none: a user who has just begun).
class MemoryDismissedHintsStore implements DismissedHintsStore {
  Set<Hint> stored;
  int saves = 0;

  MemoryDismissedHintsStore([Set<Hint> dismissed = const {}]) : stored = {...dismissed};

  @override
  Future<Set<Hint>> load() async => {...stored};

  @override
  Future<void> save(Set<Hint> hints) async {
    saves++;
    stored = {...hints};
  }
}

/// Every hint but [hints] dismissed: the screen shows [hints] once their moment has come.
Set<Hint> allBut(Iterable<Hint> hints) => {...Hint.values}..removeAll(hints);

/// The folders in memory, so a test never touches shared preferences. Starts with [stored] (none: the
/// folders the app starts with).
class MemoryHintFolderStore implements FolderStore {
  List<FolderDefinition>? stored;

  MemoryHintFolderStore([this.stored]);

  @override
  Future<List<FolderDefinition>?> load() async => stored;

  @override
  Future<void> save(List<FolderDefinition> folders) async => stored = List.of(folders);
}

/// Records the lines `describeWork` was given instead of changing a folder.
class SpyFolders extends FolderSettingsNotifier {
  final List<String> described = [];

  @override
  Future<FolderChange> describeWork(String line) async {
    described.add(line);
    return FolderChange.done;
  }
}

/// Settings of automatic synthesis in memory.
class MemorySynthesisSettingsStore implements SynthesisSettingsStore {
  SynthesisSettings? stored;

  MemorySynthesisSettingsStore([this.stored]);

  @override
  Future<SynthesisSettings?> load() async => stored;

  @override
  Future<void> save(SynthesisSettings settings) async => stored = settings;
}

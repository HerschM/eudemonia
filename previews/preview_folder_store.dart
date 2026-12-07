import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';

/// Folder storage in memory for the preview: the production folder list and editor run on it
/// (`folderStoreProvider`), so a change made in the preview is kept until the preview closes and
/// nothing is written to shared preferences.
class PreviewFolderStore implements FolderStore {
  List<FolderDefinition> _stored;

  PreviewFolderStore(List<FolderDefinition> initial) : _stored = List.of(initial);

  @override
  Future<List<FolderDefinition>?> load() async => _stored;

  @override
  Future<void> save(List<FolderDefinition> folders) async => _stored = List.of(folders);
}

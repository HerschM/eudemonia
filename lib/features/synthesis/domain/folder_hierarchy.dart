/// How the two folder levels are read: the label the language model sees for a folder and the
/// name behind a label, each child's parent as the screens need it, and the text a child folder is
/// shown as. A folder is identified by its name everywhere (names are unique across both levels);
/// these are the only places that put a parent and a child together. Pure Dart.
library;

import 'folder_definition.dart';

/// Between a parent and its child in the label the language model sees: `Work / Atlas`.
const String folderModelLabelSeparator = ' / ';

/// Between a parent and its child where a note's folder is shown as text: `Work › Atlas`.
const String folderPathSeparator = ' › ';

/// What the language model is shown for [folder] and must answer with: its name, or
/// `Parent / Child` for a folder inside another. No two folders of a valid list share a label.
String folderModelLabel(FolderDefinition folder) =>
    folder.parent == null ? folder.name : '${folder.parent}$folderModelLabelSeparator${folder.name}';

/// The name of the folder of [folders] whose [folderModelLabel] is exactly [label] (what a
/// session stores as its folder), or null when there is none.
String? folderNameForModelLabel(List<FolderDefinition> folders, String label) =>
    folders.where((f) => folderModelLabel(f) == label).firstOrNull?.name;

/// Each child folder's name with its parent's name; top-level folders are not in it.
Map<String, String> folderParentsOf(List<FolderDefinition> folders) => {
      for (final f in folders)
        if (f.parent != null) f.name: f.parent!,
    };

/// The parent of folder [name] in [parents] (see [folderParentsOf]), compared without regard to
/// case as folder names are; null for a top-level folder and for one that is not in the list.
String? folderParentOf(Map<String, String> parents, String name) {
  if (parents.isEmpty) return null;
  final exact = parents[name];
  if (exact != null) return exact;
  final lower = name.toLowerCase();
  for (final entry in parents.entries) {
    if (entry.key.toLowerCase() == lower) return entry.value;
  }
  return null;
}

/// Folder [name] as text: `Parent › Child` for a folder inside another, else its name.
String folderPathLabel(String name, Map<String, String> parents) {
  final parent = folderParentOf(parents, name);
  return parent == null ? name : '$parent$folderPathSeparator$name';
}

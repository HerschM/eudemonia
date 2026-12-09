/// The folders of a corpus speaker as the synthesis lab's corpus runner gives them to the engine
/// (`tool/synthesis_lab/README.md` Section 3). Pure Dart: no Flutter, no model.
library;

import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/domain/note_style.dart';

/// Whether the folder path [name] ends in a folder called Journal ("Journal", "Home / journal"):
/// its last segment after ` / `, ignoring case.
bool isJournalFolder(String name) => name.split(' / ').last.trim().toLowerCase() == 'journal';

/// The folders of a corpus speaker: [folders] is `'default'` (the app's default folders) or the
/// speaker's own list of `{name, description, style?}`. With [journalStyle] every Journal folder
/// (see [isJournalFolder]) has the journal style as its default: the corpus speakers' own lists
/// carry no styles, and the app's Journal folder is written as diary entries (user decision
/// 2026-12-07, `b-journal`). Without it the lists are as they stand.
List<FolderDefinition> corpusFolders(Object? folders, {required bool journalStyle}) {
  final list = folders == 'default'
      ? defaultFolders
      : [
          for (final f in (folders! as List<Object?>).cast<Map<String, Object?>>())
            FolderDefinition(
              name: f['name']! as String,
              description: f['description']! as String,
              defaultStyleId: (f['style'] as String?) ?? defaultNoteStyleId,
            ),
        ];
  return [
    for (final f in list)
      if (journalStyle && isJournalFolder(f.name)) f.copyWith(defaultStyleId: 'journal') else f,
  ];
}

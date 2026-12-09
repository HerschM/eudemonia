import 'note_style.dart';

/// A folder a thought can be filed under, with the description the language model sees.
class FolderDefinition {
  final String name;
  final String description;

  /// The style a new note in this folder is written in, and a note moved here is rewritten in
  /// (see [isFolderDefaultStyle]).
  final String defaultStyleId;

  /// The name of the folder this one is inside; null for a top-level folder. There are two levels
  /// only: a folder that has a parent holds no folders (see `folder_hierarchy.dart`).
  final String? parent;

  const FolderDefinition({
    required this.name,
    required this.description,
    this.defaultStyleId = defaultNoteStyleId,
    this.parent,
  });

  /// Keeps [parent]; [withParent] changes it.
  FolderDefinition copyWith({String? name, String? description, String? defaultStyleId}) => FolderDefinition(
        name: name ?? this.name,
        description: description ?? this.description,
        defaultStyleId: defaultStyleId ?? this.defaultStyleId,
        parent: parent,
      );

  /// This folder inside [parent], or at the top level when [parent] is null.
  FolderDefinition withParent(String? parent) =>
      FolderDefinition(name: name, description: description, defaultStyleId: defaultStyleId, parent: parent);
}

/// The default style of folder [name] in [folders]: organised when the folder is not listed or
/// its default is not one a folder can have (see [isFolderDefaultStyle]).
String folderDefaultStyle(List<FolderDefinition> folders, String name) {
  final id = folders.where((f) => f.name == name).firstOrNull?.defaultStyleId ?? defaultNoteStyleId;
  return isFolderDefaultStyle(id) ? id : defaultNoteStyleId;
}

/// The folder that always exists, always last, for text that fits no other folder.
const String uncategorizedFolderName = 'Uncategorized';

/// The name of the default folder for how the speaker feels (see [defaultFolders]); its notes are
/// diary entries.
const String journalFolderName = 'Journal';

/// The folders offered to the model when organising thoughts until the user changes them.
/// Order is the order shown in the prompt.
const List<FolderDefinition> defaultFolders = [
  FolderDefinition(
    name: 'Work',
    description: 'the job and the app or software being built; colleagues, clients, meetings, budgets, '
        'invoices, design, features, product plans, work travel.',
  ),
  FolderDefinition(
    name: 'Personal',
    description: "running the speaker's own life; shopping, errands, home, appointments, family plans, "
        'places and things to remember.',
  ),
  FolderDefinition(
    name: journalFolderName,
    description: 'how the speaker feels; mood, sleep, health, exercise, reflections on the day.',
    // User decision 2026-12-07 (`b-journal`): the notes of the Journal folder are diary entries.
    defaultStyleId: 'journal',
  ),
  FolderDefinition(
    name: 'Uncategorized',
    description: 'only when the text fits none of these or makes no sense.',
  ),
];

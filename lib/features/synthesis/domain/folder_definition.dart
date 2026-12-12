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

/// The name of the default folder for the speaker's job (see [defaultFolders]); the line about what
/// the person does, asked by a hint (Round 8, decision 9), goes into its description (see
/// [workDescriptionWith]).
const String workFolderName = 'Work';

/// The folders offered to the model when organising thoughts until the user changes them.
/// Order is the order shown in the prompt.
///
/// FR11.41, user decision 2026-12-09 (`fold-start`): the descriptions are neutral, they name no
/// trade and no software, so they fit whoever the speaker is. Measured in the lab, they file as well
/// as the earlier texts (69.9 % against 69.7 %). The fast lab holds the same texts
/// (`tool/synthesis_lab/prompts/subject_filing.json`); a test compares them.
const List<FolderDefinition> defaultFolders = [
  FolderDefinition(
    name: workFolderName,
    description: "the speaker's job, business, trade or studies, whatever it is: customers and clients, "
        'orders, colleagues and staff, projects, deadlines, money earned or owed for work.',
  ),
  FolderDefinition(
    name: 'Personal',
    description: "the speaker's private life: home, family and friends, household shopping and errands, "
        'appointments, hobbies, private money, things to remember.',
  ),
  FolderDefinition(
    name: journalFolderName,
    description: 'how the speaker feels: mood, worries, anger or joy about a day or a person, sleep and '
        'health, doubts and pride, reflections on life. Also when the feeling is about work or family.',
    // User decision 2026-12-07 (`b-journal`): the notes of the Journal folder are diary entries.
    defaultStyleId: 'journal',
  ),
  FolderDefinition(
    name: 'Uncategorized',
    description: 'only when the text fits none of these or makes no sense.',
  ),
];

/// The longest line about what the person does that a hint takes (Round 8, decision 9; see
/// [cleanWorkLine]).
const int maxWorkLineLength = 80;

/// [line], typed by the person about what they do, as the one clean line [workDescriptionWith]
/// takes: runs of whitespace as one space, trimmed, the full stops, exclamation and question marks
/// and spaces at its end removed, then cut to [maxWorkLineLength] characters (UTF-16 units, so the
/// composed description stays within its limit; a character is never cut in two) and trimmed again.
/// Empty when there is nothing to say.
String cleanWorkLine(String line) {
  var clean = line.trim().replaceAll(RegExp(r'\s+'), ' ').replaceAll(RegExp(r'[.!? ]+$'), '');
  if (clean.length > maxWorkLineLength) {
    var end = maxWorkLineLength;
    // The cut would leave the first half of a pair of units that make one character.
    final last = clean.codeUnitAt(end - 1);
    if (last >= 0xD800 && last <= 0xDBFF) end--;
    clean = clean.substring(0, end);
  }
  // Again after the cut: it may have ended on a full stop or a space in the middle of the line.
  return clean.replaceAll(RegExp(r'[.!? ]+$'), '');
}

/// The description of the Work folder with the person's own line in it (FR11.41, user decision
/// 2026-12-09, `fold-start`). [line] is cleaned and not empty (see [cleanWorkLine]). Measured in
/// the lab with a line in exactly this wording: 78 to 83 % of the thoughts filed right, against
/// 70 % with the neutral starter text. With a line of [maxWorkLineLength] it is 287 characters.
String workDescriptionWith(String line) =>
    "the speaker's job and everything done for it. About the job: $line. Its customers and clients, "
    'the jobs, orders and events done for them, suppliers, staff and colleagues, deadlines, money '
    'earned or owed for work.';

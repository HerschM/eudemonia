import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';
import 'package:eudaemonia/features/synthesis/domain/note_style.dart';

const String foldersIntro =
    'Synthesis files each note in one of these folders. The description tells it what belongs there.';

/// Under the description field of the folder editor: the description is what Synthesis reads. User
/// decision 2026-12-09 (`fold-keywords`, FR11.41): a few keywords are enough.
const String folderDescriptionHelp =
    'Synthesis reads this description to decide which notes belong in this folder. A few keywords are enough: topics, people, projects.';

/// The hint in the folder editor's empty description field.
const String folderDescriptionHint = 'A few keywords, e.g. clients, invoices, staff rota';

/// Shown under the description field when a new folder's first Save finds it empty; Save again keeps
/// it empty (user decision 2026-12-09, `fold-keywords`, FR11.41).
const String folderDescriptionAsk =
    'Add a few keywords so Synthesis knows what belongs here, or tap Save again to keep it empty.';

const String uncategorizedNote = 'Catches whatever fits no other folder. It cannot be changed.';

/// The caption of the folder editor's field that says which folder this one is inside.
const String folderParentCaption = 'Inside';

/// What that field and its chooser show for a folder that is inside no other.
const String folderTopLevelLabel = 'None (top level)';

/// Under that field when it cannot be changed: the folder holds folders, and there is no third level.
const String folderParentLockedNote = 'This folder has folders inside it, so it stays at the top level.';

String folderLimitHint() => 'You can have up to $maxFolderCount folders.';

/// Asked before a folder is deleted. [hasFolders]: it holds folders, which are kept.
String deleteFolderMessage(String name, {bool hasFolders = false}) => hasFolders
    ? 'Notes in "$name" will move to Uncategorized. The folders inside it keep their notes and move to the top level.'
    : 'Notes in "$name" will move to Uncategorized.';

/// A plain-words reason a folder change did not happen. Empty for [FolderChange.done].
String folderChangeMessage(FolderChange change) => switch (change) {
      FolderChange.done => '',
      FolderChange.nameEmpty => 'Give the folder a name.',
      FolderChange.nameTooLong => 'A folder name can be up to $maxFolderNameLength characters.',
      FolderChange.nameInvalid => 'A folder name must be a single line of text.',
      FolderChange.nameTaken => 'There is already a folder with this name.',
      FolderChange.tooManyFolders => folderLimitHint(),
      FolderChange.descriptionTooLong => 'A description can be up to $maxFolderDescriptionLength characters.',
      FolderChange.protectedFolder => 'Uncategorized cannot be changed.',
      FolderChange.notFound => 'This folder no longer exists.',
      FolderChange.styleUnknown => 'Choose one of the listed styles.',
      FolderChange.parentNotFound => 'The folder to put it in no longer exists.',
      FolderChange.parentIsChild => 'That folder is inside another folder, so it cannot hold folders.',
      FolderChange.parentProtected => 'Uncategorized cannot hold folders.',
      FolderChange.parentIsSelf => 'A folder cannot be inside itself.',
      FolderChange.hasChildren => folderParentLockedNote,
    };

/// The folder list's line for a folder's default style; null for organised, which is not shown.
String? folderStyleLine(String styleId) =>
    styleId == defaultNoteStyleId ? null : 'Style: ${noteStyleLabel(styleId)}';

import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_hierarchy.dart';
import 'package:flutter_test/flutter_test.dart';

/// Two-level folders (user decision 2026-12-07, `c-levels`, FR11.40: "a folder may contain
/// folders; there is no third level"): the pure functions every layer reads the hierarchy with.
void main() {
  const folders = [
    FolderDefinition(name: 'Work', description: 'the job.'),
    FolderDefinition(name: 'Atlas', description: 'the Atlas project.', parent: 'Work'),
    FolderDefinition(name: 'Billing', description: 'invoices.', parent: 'Work'),
    FolderDefinition(name: 'Work / Clients', description: 'customers.'),
    FolderDefinition(name: 'Uncategorized', description: 'none.'),
  ];

  group('FolderDefinition.parent', () {
    test('is null unless given; copyWith keeps it and withParent sets or clears it', () {
      expect(const FolderDefinition(name: 'X', description: 'x').parent, isNull);
      final atlas = folders[1];
      expect(atlas.copyWith(description: 'changed.').parent, 'Work');
      expect(atlas.copyWith(name: 'Apollo').parent, 'Work');
      final top = atlas.withParent(null);
      expect(top.parent, isNull);
      expect((top.name, top.description, top.defaultStyleId), (atlas.name, atlas.description, atlas.defaultStyleId));
      expect(top.withParent('Personal').parent, 'Personal');
    });
  });

  group('the label the language model sees', () {
    test('a top-level folder is its name, a child is "Parent / Child"', () {
      expect([for (final f in folders) folderModelLabel(f)],
          ['Work', 'Work / Atlas', 'Work / Billing', 'Work / Clients', 'Uncategorized']);
    });

    test('the reverse lookup returns the folder NAME for an exact label, null otherwise', () {
      expect(folderNameForModelLabel(folders, 'Work'), 'Work');
      expect(folderNameForModelLabel(folders, 'Work / Atlas'), 'Atlas');
      expect(folderNameForModelLabel(folders, 'Work / Clients'), 'Work / Clients',
          reason: 'a top-level name that holds the separator is its own label');
      expect(folderNameForModelLabel(folders, 'Atlas'), isNull, reason: 'a child is only known by its full label');
      expect(folderNameForModelLabel(folders, 'work / atlas'), isNull, reason: 'exact case');
      expect(folderNameForModelLabel(folders, 'Work/Atlas'), isNull);
      expect(folderNameForModelLabel(folders, 'Ideas'), isNull);
    });
  });

  group('the hierarchy as the screens read it', () {
    test('folderParentsOf maps each child to its parent and leaves top-level folders out', () {
      expect(folderParentsOf(folders), {'Atlas': 'Work', 'Billing': 'Work'});
      expect(folderParentsOf(defaultFolders), isEmpty);
    });

    test('folderParentOf looks a name up without regard to case', () {
      final parents = folderParentsOf(folders);
      expect(folderParentOf(parents, 'Atlas'), 'Work');
      expect(folderParentOf(parents, 'atlas'), 'Work');
      expect(folderParentOf(parents, 'Work'), isNull);
      expect(folderParentOf(parents, 'Ideas'), isNull);
      expect(folderParentOf(const {}, 'Atlas'), isNull);
    });

    test('a child is shown as "Parent › Child", any other folder as its name', () {
      final parents = folderParentsOf(folders);
      expect(folderPathLabel('Atlas', parents), 'Work › Atlas');
      expect(folderPathLabel('Work', parents), 'Work');
      expect(folderPathLabel('Ideas', parents), 'Ideas', reason: 'a folder that is not in the list');
      expect(folderPathLabel('Atlas', const {}), 'Atlas');
    });
  });
}

import 'package:flutter/material.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_hierarchy.dart';
import 'package:eudaemonia/features/synthesis/presentation/note_folder_sheet.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';

/// What the user can do to one note in Edit mode: file it under a folder (a chooser sheet with a
/// search field, see `NoteFolderSheet`; the chip names the note's folder, `Parent › Child` for a
/// folder inside another), choose its style, edit its text, merge it into another
/// note, delete it, and copy it (`note_copy_button`, when [onCopy] is given). Every action is drawn in
/// the one colour [actionColor] (user decision 2026-12-13: all but `Merge` were grey, and "it feels like
/// those options are not available"). Pure presentational widget; every action is a callback. Keys, all
/// from the session's `clusterId`:
/// `cluster_folder_dropdown_<id>`, `style_button_<id>`, `edit_text_button_<id>`, `merge_button_<id>`
/// and `delete_cluster_<id>`.
class NoteActionRow extends StatelessWidget {
  final String clusterId;
  final String folder;

  /// The folders to choose from; the note's own [folder] is offered even when it is not among them.
  final List<String> folderNames;

  /// Each folder that is inside another, with that folder's name (see `folderParentsOf`).
  final Map<String, String> folderParents;

  /// The label of the style the note is written in (or `Edited by hand`).
  final String styleLabel;

  /// Merge needs another note to merge into.
  final bool canMerge;
  final ValueChanged<String> onFolderChanged;
  final VoidCallback onStyle;
  final VoidCallback onEditText;
  final VoidCallback onMerge;
  final VoidCallback onDelete;

  /// Copies the note as plain text; null leaves the copy control out.
  final VoidCallback? onCopy;

  /// The colour of every action of the row: the one `Merge` always had.
  static const Color actionColor = AppColors.accentAction;

  const NoteActionRow({
    super.key,
    required this.clusterId,
    required this.folder,
    required this.folderNames,
    required this.styleLabel,
    required this.canMerge,
    required this.onFolderChanged,
    required this.onStyle,
    required this.onEditText,
    required this.onMerge,
    required this.onDelete,
    this.onCopy,
    this.folderParents = const {},
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _ActionChip(
          key: Key('cluster_folder_dropdown_$clusterId'),
          icon: Icons.folder_outlined,
          label: folderPathLabel(folder, folderParents),
          trailing: Icons.arrow_drop_down,
          tooltip: 'Move to folder',
          onTap: () async {
            final chosen = await NoteFolderSheet.show(context,
                current: folder, folderNames: folderNames, folderParents: folderParents);
            if (chosen != null && chosen != folder) onFolderChanged(chosen);
          },
        ),
        _ActionChip(
          key: Key('style_button_$clusterId'),
          icon: Icons.draw_outlined,
          prefix: 'Style',
          label: styleLabel,
          trailing: Icons.arrow_drop_down,
          tooltip: 'Change style',
          onTap: onStyle,
        ),
        _ActionChip(
          key: Key('edit_text_button_$clusterId'),
          icon: Icons.edit_outlined,
          label: 'Edit text',
          onTap: onEditText,
        ),
        if (canMerge)
          _ActionChip(
            key: Key('merge_button_$clusterId'),
            icon: Icons.merge_type,
            label: 'Merge',
            tooltip: 'Merge with another note',
            onTap: onMerge,
          ),
        _ActionChip(
          key: Key('delete_cluster_$clusterId'),
          icon: Icons.delete_outline,
          label: 'Delete',
          tooltip: 'Delete note',
          onTap: onDelete,
        ),
        if (onCopy != null)
          Tooltip(
            message: 'Copy note',
            child: InkWell(
              key: const Key('note_copy_button'),
              borderRadius: BorderRadius.circular(AppColors.badgeRadius),
              onTap: onCopy,
              child: const SizedBox(
                width: 32,
                height: 32,
                child: Icon(Icons.copy_outlined, size: 16, color: actionColor),
              ),
            ),
          ),
      ],
    );
  }
}

class _ActionChip extends StatelessWidget {
  final IconData icon;
  final IconData? trailing;

  /// A dimmer word before the [label], e.g. `Style` before the name of the style.
  final String? prefix;
  final String label;
  final String? tooltip;
  final VoidCallback onTap;

  const _ActionChip({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.trailing,
    this.prefix,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    const color = NoteActionRow.actionColor;
    Widget chip = Material(
      color: color.withValues(alpha: 0.12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppColors.badgeRadius),
        side: BorderSide(color: color.withValues(alpha: 0.24)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 32),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 14, color: color),
                const SizedBox(width: 5),
                if (prefix != null) ...[
                  Text(prefix!, style: TextStyle(fontSize: 11, color: color.withValues(alpha: 0.7))),
                  const SizedBox(width: 5),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color),
                  ),
                ),
                if (trailing != null) Icon(trailing, size: 16, color: color),
              ],
            ),
          ),
        ),
      ),
    );
    if (tooltip != null) chip = Tooltip(message: tooltip!, child: chip);
    return chip;
  }
}

import 'package:flutter/material.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';

/// The one Save / Cancel bar of an in-place edit (a thought on Capture, a note's text on
/// Synthesis), a full-width strip the shell shows directly above the keyboard, or at the bottom of
/// the screen while the keyboard is down. A tap on it counts as a tap inside the text field, so it
/// never takes the focus from the text. Pure presentational widget.
/// Keys: `edit_commit_cancel`, `edit_commit_save`.
class EditCommitBar extends StatelessWidget {
  final VoidCallback onCancel;
  final VoidCallback onSave;

  const EditCommitBar({super.key, required this.onCancel, required this.onSave});

  @override
  Widget build(BuildContext context) {
    return TextFieldTapRegion(
      child: Material(
        color: AppColors.surfaceElevated,
        child: DecoratedBox(
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.borderSubtle))),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  key: const Key('edit_commit_cancel'),
                  onPressed: onCancel,
                  child: const Text('Cancel', style: TextStyle(color: AppColors.textSecondary)),
                ),
                const SizedBox(width: 8),
                TextButton(
                  key: const Key('edit_commit_save'),
                  style: TextButton.styleFrom(
                    backgroundColor: AppColors.accentAction,
                    foregroundColor: AppColors.onAccent,
                  ),
                  onPressed: onSave,
                  child: const Text('Save', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

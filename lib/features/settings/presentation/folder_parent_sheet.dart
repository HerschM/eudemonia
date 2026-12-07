import 'package:flutter/material.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';
import 'folder_texts.dart';

/// Modal bottom sheet that chooses the folder another folder is inside: the row `None (top level)`
/// (`folder_parent_none`) and one row per folder that can hold folders
/// (`folder_parent_option_<name>`), the chosen one marked with a check. Choosing a row closes the
/// sheet and returns the choice. Neutral colours, as in `FolderStyleSheet`.
class FolderParentSheet extends StatelessWidget {
  /// The folder chosen now; null is the top level.
  final String? selected;

  /// The folders that can hold this one, in list order.
  final List<String> candidates;

  const FolderParentSheet({super.key, required this.selected, required this.candidates});

  /// The choice, `parent` null for the top level; null when the sheet was dismissed.
  static Future<({String? parent})?> show(
    BuildContext context, {
    required String? selected,
    required List<String> candidates,
  }) {
    return showModalBottomSheet<({String? parent})>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppColors.modalRadius)),
      ),
      builder: (_) => FolderParentSheet(selected: selected, candidates: candidates),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.textTertiary.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            folderParentCaption,
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
          ),
          const SizedBox(height: 12),
          // Every row is built at once (at most the folder limit), so each one can be found and scrolled to.
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _option(context, key: const Key('folder_parent_none'), label: folderTopLevelLabel, parent: null),
                  for (final name in candidates) ...[
                    const SizedBox(height: 8),
                    _option(context, key: Key('folder_parent_option_$name'), label: name, parent: name),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _option(BuildContext context, {required Key key, required String label, required String? parent}) {
    final chosen = parent == selected;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: key,
        borderRadius: BorderRadius.circular(AppColors.buttonRadius),
        onTap: () => Navigator.pop(context, (parent: parent)),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: chosen ? AppColors.surfaceElevated : AppColors.surface,
            borderRadius: BorderRadius.circular(AppColors.buttonRadius),
            border: Border.all(
              color: chosen ? AppColors.borderFocus : AppColors.borderSubtle,
              width: chosen ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: chosen ? FontWeight.w700 : FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (chosen) ...[
                const SizedBox(width: 8),
                const Icon(Icons.check, size: 20, color: AppColors.textPrimary),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

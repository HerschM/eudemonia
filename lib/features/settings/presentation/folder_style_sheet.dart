import 'package:flutter/material.dart';
import 'package:eudaemonia/features/synthesis/domain/note_style.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';

/// Modal bottom sheet that lists the note styles a folder can default to: the offered styles (see
/// [offeredNoteStyles]) and, when the folder's own style is a hidden one, that style too (see
/// [pickerNoteStyles]); one row per style (`folder_style_option_<id>`) with its name and its
/// description under it, the chosen one marked with a check; Original words is the last row.
/// Choosing a row closes the sheet and returns the style's id. Neutral colours, as in the restyle
/// sheet.
class FolderStyleSheet extends StatelessWidget {
  final String selectedId;

  const FolderStyleSheet({super.key, required this.selectedId});

  /// The rows for a folder whose style is [selectedId].
  static List<({String id, String label, String description})> _options(String selectedId) => [
        for (final s in pickerNoteStyles(selectedId)) (id: s.id, label: s.label, description: s.description),
        (id: originalWordsStyleId, label: originalWordsLabel, description: originalWordsDescription),
      ];

  /// The chosen style's id, null when the sheet was dismissed.
  static Future<String?> show(BuildContext context, {required String selectedId}) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppColors.modalRadius)),
      ),
      builder: (_) => FolderStyleSheet(selectedId: selectedId),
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
            'Default style',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
          ),
          const SizedBox(height: 12),
          // Every row is built at once (a short, fixed list), so each one can be found and scrolled to.
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (index, style) in _options(selectedId).indexed) ...[
                    if (index > 0) const SizedBox(height: 8),
                    _option(context, style),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _option(BuildContext context, ({String id, String label, String description}) style) {
    final selected = style.id == selectedId;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: Key('folder_style_option_${style.id}'),
        borderRadius: BorderRadius.circular(AppColors.buttonRadius),
        onTap: () => Navigator.pop(context, style.id),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: selected ? AppColors.surfaceElevated : AppColors.surface,
            borderRadius: BorderRadius.circular(AppColors.buttonRadius),
            border: Border.all(
              color: selected ? AppColors.borderFocus : AppColors.borderSubtle,
              width: selected ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      style.label,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      style.description,
                      style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              if (selected) ...[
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

import 'package:flutter/material.dart';
import 'package:eudaemonia/features/synthesis/domain/note_style.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';

/// One row of the style picker, made from a [NoteStyleSpec]; the style's prompt stays in the domain.
class StylePreset {
  final String id;
  final String name;
  final IconData icon;
  final String description;

  const StylePreset({
    required this.id,
    required this.name,
    required this.icon,
    required this.description,
  });

  static const Map<String, IconData> _icons = {
    'organised': Icons.view_agenda_outlined,
    'concise': Icons.bolt,
    'bullets': Icons.format_list_bulleted,
    'professional': Icons.business_center,
    'journal': Icons.spa,
    'actionable': Icons.checklist,
    'casual': Icons.chat_bubble_outline,
  };

  /// The styles the picker offers, in picker order (see [offeredNoteStyles]).
  static final List<StylePreset> defaultPresets = [for (final s in offeredNoteStyles) _of(s)];

  /// The style rows of the picker of a note whose style is [currentId]: [defaultPresets], then that
  /// style as an extra when it is a hidden one (see [pickerNoteStyles]).
  static List<StylePreset> presetsFor(String currentId) => [for (final s in pickerNoteStyles(currentId)) _of(s)];

  static StylePreset _of(NoteStyleSpec s) =>
      StylePreset(id: s.id, name: s.label, icon: _icons[s.id] ?? Icons.draw_outlined, description: s.description);

  /// The note as its thoughts were captured, without the model; the sheet's last row.
  static const StylePreset originalWords = StylePreset(
    id: originalWordsStyleId,
    name: originalWordsLabel,
    icon: Icons.format_quote,
    description: originalWordsDescription,
  );
}

/// The style sheet: `Write again` first (key `style_write_again`, only with [onWriteAgain]), then
/// the offered styles (plus the note's own when it is a hidden one, marked active), then `Original
/// words` (key `style_original_words`). Choosing a row closes it.
class StyleRewriterModal extends StatelessWidget {
  final String sequenceLabel;
  final String selectedPresetId;
  final ValueChanged<StylePreset>? onSelectPreset;

  /// Writes the note again from its thoughts in [selectedPresetId]; null hides the row (a note
  /// edited by hand or in Original words has no model style to repeat).
  final VoidCallback? onWriteAgain;

  const StyleRewriterModal({
    super.key,
    required this.sequenceLabel,
    this.selectedPresetId = defaultNoteStyleId,
    this.onSelectPreset,
    this.onWriteAgain,
  });

  static Future<void> show(
    BuildContext context, {
    required String sequenceLabel,
    String selectedPresetId = defaultNoteStyleId,
    ValueChanged<StylePreset>? onSelectPreset,
    VoidCallback? onWriteAgain,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppColors.modalRadius),
        ),
      ),
      builder: (context) => StyleRewriterModal(
        sequenceLabel: sequenceLabel,
        selectedPresetId: selectedPresetId,
        onSelectPreset: onSelectPreset,
        onWriteAgain: onWriteAgain,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final writeAgain = onWriteAgain;
    final rows = <Widget>[
      if (writeAgain != null)
        _StyleRow(
          key: const Key('style_write_again'),
          icon: Icons.refresh,
          name: 'Write again',
          description: "From this note's thoughts, in the current style (${noteStyleLabel(selectedPresetId)}).",
          selected: false,
          onTap: () {
            Navigator.pop(context);
            writeAgain();
          },
        ),
      for (final preset in [...StylePreset.presetsFor(selectedPresetId), StylePreset.originalWords])
        _StyleRow(
          key: preset.id == originalWordsStyleId ? const Key('style_original_words') : null,
          icon: preset.icon,
          name: preset.name,
          description: preset.description,
          selected: preset.id == selectedPresetId,
          onTap: () {
            Navigator.pop(context);
            onSelectPreset?.call(preset);
          },
        ),
    ];
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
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
            Row(
              children: [
                const Icon(Icons.draw_outlined, color: AppColors.textPrimary, size: 20),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'AI Style Re-Writer',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.numberBadgeBg,
                    borderRadius: BorderRadius.circular(AppColors.badgeRadius),
                  ),
                  child: Text(
                    sequenceLabel,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppColors.numberBadgeText,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Select an on-device prompt preset to rewrite this synthesized note:',
              style: TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary.withValues(alpha: 0.8),
              ),
            ),
            const SizedBox(height: 16),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: rows.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) => rows[index],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One row of the sheet: icon, name (with `Active` and a check when [selected]) and one line.
class _StyleRow extends StatelessWidget {
  final IconData icon;
  final String name;
  final String description;
  final bool selected;
  final VoidCallback onTap;

  const _StyleRow({
    super.key,
    required this.icon,
    required this.name,
    required this.description,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isSelected = selected;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppColors.buttonRadius),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.surfaceElevated : AppColors.surface,
            borderRadius: BorderRadius.circular(AppColors.buttonRadius),
            border: Border.all(
              color: isSelected
                  ? AppColors.borderFocus
                  : AppColors.borderSubtle,
              width: isSelected ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.textPrimary
                      .withValues(alpha: isSelected ? 0.12 : 0.06),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon,
                    color: isSelected
                        ? AppColors.textPrimary
                        : AppColors.textSecondary,
                    size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            name,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: isSelected
                                  ? FontWeight.bold
                                  : FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        if (isSelected) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.textPrimary
                                  .withValues(alpha: 0.12),
                              borderRadius:
                                  BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'Active',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      description,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary
                            .withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                ),
              ),
              if (isSelected)
                const Icon(Icons.check,
                    color: AppColors.textPrimary, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

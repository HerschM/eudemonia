import 'package:flutter/material.dart';
import 'package:eudaemonia/features/home/presentation/in_place_text_editor.dart';
import 'package:eudaemonia/features/synthesis/presentation/note_markdown_view.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_texts.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';

/// A note's text edited where it stands: an [InPlaceTextEditor] holding the note's Markdown source
/// at its full height, in the read text's style, focused at once with the caret at
/// [initialCaretOffset] (about where the text was tapped) or at the end. Save and
/// Cancel are the shell's bar (Round 6, decision 3). [onSave] reports whether the text was accepted:
/// an accepted text ends the editing (the owner removes this widget), a refused one (empty) shows
/// [emptyNoteRefusal] under the text and keeps what was typed. [onChanged] tells the owner what is
/// typed so a draft survives this widget being scrolled away. Keys: `note_edit_field`, `note_edit_error`.
class NoteTextEditor extends StatefulWidget {
  final String initialText;
  final int? initialCaretOffset;
  final Future<bool> Function(String text) onSave;
  final VoidCallback onCancel;
  final ValueChanged<String>? onChanged;

  const NoteTextEditor({
    super.key,
    required this.initialText,
    this.initialCaretOffset,
    required this.onSave,
    required this.onCancel,
    this.onChanged,
  });

  @override
  State<NoteTextEditor> createState() => _NoteTextEditorState();
}

class _NoteTextEditorState extends State<NoteTextEditor> {
  bool _refused = false;

  Future<bool> _save(String text) async {
    final accepted = await widget.onSave(text);
    if (mounted && !accepted) setState(() => _refused = true);
    return accepted;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InPlaceTextEditor(
          fieldKey: const Key('note_edit_field'),
          initialText: widget.initialText,
          initialCaretOffset: widget.initialCaretOffset,
          style: NoteMarkdownView.defaultStyle,
          onSave: _save,
          onCancel: widget.onCancel,
          onChanged: (text) {
            widget.onChanged?.call(text);
            if (_refused) setState(() => _refused = false);
          },
        ),
        if (_refused)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              emptyNoteRefusal,
              key: Key('note_edit_error'),
              style: TextStyle(fontSize: 12, color: AppColors.accentError),
            ),
          ),
      ],
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/features/home/application/shell_state.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';

/// Room a text field keeps at the end of every line for its caret (`RenderEditable`: a 1 px gap
/// plus the caret's width, [inPlaceCaretWidth]). A read text that leaves the same room breaks its
/// lines where the editor does, so turning it into the editor moves no word.
const double inPlaceCaretWidth = 2.0;
const double inPlaceCaretMargin = 1.0 + inPlaceCaretWidth;

/// A text edited where it stands (Round 6, decision 3): a field of the text's full height (no
/// maximum, never a scrolling box of its own) in the [style], width and place of the read text,
/// marked only by a thin outline drawn outside it, so the card around it keeps its length. The page
/// scrolls; the field keeps its caret line in view above the keyboard and the Save / Cancel bar.
///
/// Save and Cancel are not part of it: while it is open it is the shell's [activeInPlaceEditProvider],
/// whose bar calls [onSave] (true when the text was accepted; the owner then closes the editor) and
/// [onCancel]. One edit at a time: an editor opened while another is active shows its text unchanged
/// and closes itself at once through [onCancel]. Focused when it opens, with the caret at
/// [initialCaretOffset] (where the user tapped) or at the end.
class InPlaceTextEditor extends ConsumerStatefulWidget {
  final Key? fieldKey;
  final String initialText;
  final int? initialCaretOffset;
  final TextStyle? style;
  final Future<bool> Function(String text) onSave;
  final VoidCallback onCancel;
  final ValueChanged<String>? onChanged;

  const InPlaceTextEditor({
    super.key,
    this.fieldKey,
    required this.initialText,
    this.initialCaretOffset,
    this.style,
    required this.onSave,
    required this.onCancel,
    this.onChanged,
  });

  @override
  ConsumerState<InPlaceTextEditor> createState() => _InPlaceTextEditorState();
}

class _InPlaceTextEditorState extends ConsumerState<InPlaceTextEditor> {
  late final TextEditingController _controller = TextEditingController(text: widget.initialText)
    ..selection = TextSelection.collapsed(
      offset: (widget.initialCaretOffset ?? widget.initialText.length).clamp(0, widget.initialText.length),
    );
  late final ActiveInPlaceEditNotifier _registry;
  late final InPlaceEdit _edit = InPlaceEdit(save: _save, cancel: () => widget.onCancel());

  /// Another edit was active when this one opened.
  bool _refused = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _registry = ref.read(activeInPlaceEditProvider.notifier);
    _refused = ref.read(activeInPlaceEditProvider) != null;
    // A provider cannot change while the tree is being built: register (or step back) after it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_refused || !_registry.begin(_edit)) widget.onCancel();
    });
  }

  @override
  void dispose() {
    // Nor while the tree is being torn down.
    final registry = _registry;
    final edit = _edit;
    scheduleMicrotask(() => registry.end(edit));
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    if (_saving) return;
    _saving = true;
    unawaited(widget.onSave(_controller.text).whenComplete(() {
      if (mounted) _saving = false;
    }));
  }

  @override
  Widget build(BuildContext context) {
    if (_refused) return Text(widget.initialText, style: widget.style);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        TextField(
          key: widget.fieldKey,
          controller: _controller,
          autofocus: true,
          maxLines: null,
          keyboardType: TextInputType.multiline,
          style: widget.style,
          cursorWidth: inPlaceCaretWidth,
          cursorColor: AppColors.accentAction,
          onChanged: widget.onChanged,
          decoration: const InputDecoration.collapsed(hintText: null),
        ),
        // The focus outline sits outside the text, so no word moves.
        Positioned(
          left: -6,
          top: -4,
          right: -6,
          bottom: -4,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.accentAction.withValues(alpha: 0.6)),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

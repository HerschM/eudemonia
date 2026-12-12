import 'package:flutter/material.dart';
import 'package:eudaemonia/features/home/presentation/in_place_text_editor.dart';
import 'package:eudaemonia/features/synthesis/domain/note_style.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_cluster.dart';
import 'package:eudaemonia/features/synthesis/presentation/note_action_row.dart';
import 'package:eudaemonia/features/synthesis/presentation/note_copy.dart';
import 'package:eudaemonia/features/synthesis/presentation/note_markdown.dart';
import 'package:eudaemonia/features/synthesis/presentation/note_markdown_view.dart';
import 'package:eudaemonia/features/synthesis/presentation/note_text_editor.dart';
import 'package:eudaemonia/features/synthesis/presentation/raw_thoughts_list.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_texts.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';

/// An opened note. Read mode: the formatted note (its checklist can be ticked) and under it the
/// quiet link `From 3 thoughts ▾` that reveals the thoughts as a plain list. Edit mode: also the
/// note's actions above it, a line saying so when the note was edited by hand, and a Move Out
/// button on every thought. In both modes a Copy button (`note_copy_button`: at the right end of
/// the `From N thoughts` row in Read mode, in the action row in Edit mode) and a long press on
/// the note copy it as plain text; the note's text has the full width. The note's title is not repeated here: its row shows it.
/// A tap on the note's text (a tick box takes its own tap) asks to edit it ([onEditText], as the
/// `Edit text` action does); while [editing] the text is a [NoteTextEditor] in its place (and a
/// long press no longer copies), with the caret about where the text was tapped (at the end after
/// `Edit text`). With [onOpenThought] a thought in the list opens in Capture. A note in its own words
/// (Round 8, answer r8-01) has one small line under its text, in both modes, that says the model could
/// not write it, and with [onWriteAgain] a `Write again` button beside it.
/// Pure presentational widget.
class NoteBody extends StatefulWidget {
  final SynthesisCluster note;
  final bool editMode;
  final List<String> folderNames;

  /// Each folder that is inside another, with that folder's name (see `folderParentsOf`).
  final Map<String, String> folderParents;

  /// Merge needs another note to merge into.
  final bool canMerge;
  final void Function(int taskIndex, bool checked) onTaskToggled;
  final VoidCallback onToggleThoughts;
  final ValueChanged<String> onFolderChanged;
  final VoidCallback onStyle;
  final VoidCallback onEditText;
  final VoidCallback onMerge;
  final VoidCallback onDelete;
  final ValueChanged<SynthesisOriginNote> onMoveOut;

  /// The note's text is being edited in place; needs [onSaveText] and [onCancelEdit].
  final bool editing;

  /// What the editor starts with (a draft kept while it was scrolled away); the note's text when null.
  final String? draftText;
  final Future<bool> Function(String text)? onSaveText;
  final VoidCallback? onCancelEdit;
  final ValueChanged<String>? onDraftChanged;
  final ValueChanged<int>? onOpenThought;

  /// Asks the model to write a note in its own words again (see [SynthesisCluster.isOwnWords]); the
  /// button is not shown without it.
  final VoidCallback? onWriteAgain;

  /// A hint about the note's actions (Round 8, decision 10), shown directly under them in Edit mode.
  final Widget? actionsHint;

  const NoteBody({
    super.key,
    required this.note,
    required this.editMode,
    required this.folderNames,
    required this.canMerge,
    required this.onTaskToggled,
    required this.onToggleThoughts,
    required this.onFolderChanged,
    required this.onStyle,
    required this.onEditText,
    required this.onMerge,
    required this.onDelete,
    required this.onMoveOut,
    this.editing = false,
    this.draftText,
    this.onSaveText,
    this.onCancelEdit,
    this.onDraftChanged,
    this.onOpenThought,
    this.onWriteAgain,
    this.actionsHint,
    this.folderParents = const {},
  }) : assert(!editing || (onSaveText != null && onCancelEdit != null), 'an editing note needs onSaveText and onCancelEdit');

  @override
  State<NoteBody> createState() => _NoteBodyState();
}

class _NoteBodyState extends State<NoteBody> {
  /// Where the caret starts when the editing was asked for by a tap on the text.
  int? _tapCaretOffset;

  @override
  void didUpdateWidget(covariant NoteBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.editing && !widget.editing) _tapCaretOffset = null;
  }

  void _editFromAction() {
    _tapCaretOffset = null;
    widget.onEditText();
  }

  /// The place in the note's Markdown source under [local], a point in the formatted text [maxWidth]
  /// wide. Cheap and close, not exact: the source is laid out in the editor's style and width, its
  /// title line (not shown in the formatted text) taken into account; the Markdown marks and the
  /// spacing between blocks make the caret land within a line or two of the tap.
  int _sourceOffsetAt(BuildContext context, Offset local, double maxWidth) {
    final source = widget.note.synthesizedContent;
    final painter = TextPainter(
      text: TextSpan(text: source, style: DefaultTextStyle.of(context).style.merge(NoteMarkdownView.defaultStyle)),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: maxWidth);
    final blocks = parseNoteMarkdown(source);
    var shift = 0.0;
    if (blocks.isNotEmpty && blocks.first.kind == NoteBlockKind.title) {
      final title = RegExp(r'^\s*[^\n]*\n\s*').firstMatch(source);
      if (title != null) shift = painter.getOffsetForCaret(TextPosition(offset: title.end), Rect.zero).dy;
    }
    final offset = painter.getPositionForOffset(local.translate(0, shift)).offset;
    painter.dispose();
    return offset;
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onLongPress: widget.editing ? null : () => copyNote(context, widget.note),
      child: _content(context),
    );
  }

  /// The line of a note in its own words, with `Write again` under it.
  Widget _ownWordsMarker(SynthesisCluster note) {
    final writeAgain = widget.onWriteAgain;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            ownWordsNotice,
            key: Key('own_words_notice_${note.clusterId}'),
            style: TextStyle(fontSize: 11, height: 1.35, color: AppColors.textSecondary.withValues(alpha: 0.85)),
          ),
          if (writeAgain != null)
            TextButton(
              key: Key('own_words_write_again_${note.clusterId}'),
              onPressed: writeAgain,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.accentAction,
                minimumSize: const Size(48, 40),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                alignment: Alignment.centerLeft,
                textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
              child: const Text(ownWordsWriteAgain),
            ),
        ],
      ),
    );
  }

  Widget _content(BuildContext context) {
    final note = widget.note;
    final editMode = widget.editMode;
    final editing = widget.editing;
    final thoughtCount = note.originNotes.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (editMode) ...[
          NoteActionRow(
            clusterId: note.clusterId,
            folder: note.folder,
            folderNames: widget.folderNames,
            folderParents: widget.folderParents,
            styleLabel: noteStyleLabel(note.appliedStyleId),
            canMerge: widget.canMerge,
            onFolderChanged: widget.onFolderChanged,
            onStyle: widget.onStyle,
            onEditText: _editFromAction,
            onMerge: widget.onMerge,
            onDelete: widget.onDelete,
            // The one Copy control of Edit mode sits with the other actions.
            onCopy: () => copyNote(context, note),
          ),
          if (widget.actionsHint != null) Padding(padding: const EdgeInsets.only(top: 8), child: widget.actionsHint),
          if (note.isHandEdited)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                handEditedNotice,
                key: Key('hand_edited_notice_${note.clusterId}'),
                style: TextStyle(fontSize: 11, height: 1.35, color: AppColors.textSecondary.withValues(alpha: 0.85)),
              ),
            ),
          const SizedBox(height: 12),
        ],
        if (editing)
          NoteTextEditor(
            initialText: widget.draftText ?? note.synthesizedContent,
            // A kept draft is another text: its caret goes to the end.
            initialCaretOffset: (widget.draftText ?? note.synthesizedContent) == note.synthesizedContent ? _tapCaretOffset : null,
            onSave: widget.onSaveText!,
            onCancel: widget.onCancelEdit!,
            onChanged: widget.onDraftChanged,
          )
        else
          LayoutBuilder(
            builder: (context, constraints) => GestureDetector(
              key: Key('note_text_tap_${note.clusterId}'),
              behavior: HitTestBehavior.opaque,
              onTapUp: (details) {
                _tapCaretOffset =
                    _sourceOffsetAt(context, details.localPosition, constraints.maxWidth - inPlaceCaretMargin);
                widget.onEditText();
              },
              child: NoteMarkdownView(text: note.synthesizedContent, hideTitle: true, onTaskToggled: widget.onTaskToggled),
            ),
          ),
        if (note.isOwnWords && !editing) _ownWordsMarker(note),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  InkWell(
                    key: Key('expand_raw_notes_${note.clusterId}'),
                    borderRadius: BorderRadius.circular(6),
                    onTap: widget.onToggleThoughts,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            describeNoteOrigin(thoughtCount),
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.accentAction),
                          ),
                          Icon(
                            note.isExpanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                            size: 16,
                            color: AppColors.accentAction,
                          ),
                        ],
                      ),
                    ),
                  ),
                  Text(
                    describeSessionSpan(note.sessionStart, note.sessionDuration),
                    style: TextStyle(fontSize: 11, color: AppColors.textSecondary.withValues(alpha: 0.8)),
                  ),
                ],
              ),
            ),
            // Read mode's Copy control, at the right end of this row; Edit mode has it in its actions.
            if (!editMode)
              Tooltip(
                message: 'Copy note',
                child: InkWell(
                  key: const Key('note_copy_button'),
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => copyNote(context, note),
                  child: const Padding(
                    padding: EdgeInsets.all(8),
                    child: Icon(Icons.copy_outlined, size: 18, color: AppColors.textSecondary),
                  ),
                ),
              ),
          ],
        ),
        if (note.isExpanded)
          RawThoughtsList(
            thoughts: note.originNotes,
            onMoveOut: editMode ? widget.onMoveOut : null,
            onOpenThought: widget.onOpenThought,
          ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:eudaemonia/core/formatting/thought_timestamp.dart';
import 'package:eudaemonia/features/ai_processing/audio_queue_item.dart';
import 'package:eudaemonia/features/home/presentation/in_place_text_editor.dart';
import 'package:eudaemonia/features/notes/presentation/synthesis_failure_texts.dart';
import 'package:eudaemonia/features/synthesis/application/thought_synthesis_state.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';
import 'package:eudaemonia/features/theme/app_icons.dart';
import 'package:eudaemonia/features/theme/widgets/unread_dot.dart';
import 'package:eudaemonia/features/theme/widgets/voice_wave_indicator.dart';
import '../data/note_model.dart';

class ThoughtCard extends StatefulWidget {
  final Note note;
  final bool isPlaying;
  final VoidCallback? onPlayAudio;
  final ValueChanged<String>? onEdit;
  final VoidCallback? onRetry;

  /// Asks for another go at writing this thought into a note (Round 8, decision 4): the button of a
  /// thought Synthesis could not write. A failed recording keeps its own [onRetry].
  final VoidCallback? onRetrySynthesis;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onDelete;

  /// Copies the thought's text (given, as shown now, including a just-saved edit). Shows the Copy
  /// button on a thought that has text, and makes a long press on the card copy it.
  final ValueChanged<String>? onCopy;
  final int? sequenceNumber;
  final bool isSelected;
  final bool isSelectionMode;

  /// The card glows for a moment: it is the thought just brought into view.
  final bool highlighted;

  /// The label of the note that consumed this thought, as the user reads it (e.g. `#N-02`).
  final String? synthesizedSessionLabel;

  /// Opens the session that consumed this thought; makes the Synthesized badge a button.
  final VoidCallback? onOpenSession;

  /// A tap on the text of a synthesized thought, where a waiting thought would start editing: the
  /// owner tells the user that it is edited in its note (Round 6, decision 14). The tap also counts
  /// as a tap on the card.
  final VoidCallback? onTapSynthesizedText;

  const ThoughtCard({
    super.key,
    required this.note,
    this.isPlaying = false,
    this.onPlayAudio,
    this.onEdit,
    this.onRetry,
    this.onRetrySynthesis,
    this.onTap,
    this.onLongPress,
    this.onDelete,
    this.onCopy,
    this.sequenceNumber,
    this.isSelected = false,
    this.isSelectionMode = false,
    this.highlighted = false,
    this.synthesizedSessionLabel,
    this.onOpenSession,
    this.onTapSynthesizedText,
  });

  @override
  State<ThoughtCard> createState() => _ThoughtCardState();
}

/// The play button's icon at the start of the header.
const double _playIconSize = 32;

/// The box the play button takes (its touch target, the Material minimum), which the pen of a
/// written thought takes too, so both sit exactly alike.
const double _leadingControlBox = kMinInteractiveDimension;

class _ThoughtCardState extends State<ThoughtCard> with SingleTickerProviderStateMixin {
  late AnimationController _shimmerController;
  late Animation<double> _shimmerAnimation;
  bool _isEditing = false;

  /// Where the caret starts in the editor: where the text was tapped, or the end (null).
  int? _editCaretOffset;
  String? _editedText;

  String get _currentText => _editedText ?? widget.note.correctedText;

  /// Whether there is text to copy: a processed or synthesized thought, not an empty one.
  bool get _isCopyable =>
      widget.onCopy != null &&
      (widget.note.state == ThoughtState.processed || widget.note.state == ThoughtState.synthesized) &&
      _currentText.isNotEmpty;

  /// A tap on the text edits it: the same thought, under the same condition, as the Edit button.
  bool get _canEditInline => widget.note.state == ThoughtState.processed && !_isEditing;

  void _startEditing({int? caretOffset}) => setState(() {
        _isEditing = true;
        _editCaretOffset = caretOffset;
      });

  void _stopEditing() => setState(() => _isEditing = false);

  /// The editor's Save (from the shell's bar): the card shows the new text at once and hands it on.
  Future<bool> _saveEdit(String text) async {
    setState(() {
      _isEditing = false;
      _editedText = text;
    });
    widget.onEdit?.call(text);
    return true;
  }

  TextStyle? _bodyTextStyle(BuildContext context) =>
      Theme.of(context).textTheme.bodyLarge?.copyWith(fontSize: 15, height: 1.4);

  /// The text position under [local] (a point in the read text) when the text is [maxWidth] wide.
  int _textOffsetAt(BuildContext context, Offset local, double maxWidth) {
    final painter = TextPainter(
      text: TextSpan(text: _currentText, style: DefaultTextStyle.of(context).style.merge(_bodyTextStyle(context))),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: maxWidth);
    final offset = painter.getPositionForOffset(local).offset;
    painter.dispose();
    return offset;
  }

  /// Synthesis could not write this thought (Round 8, decision 4): it is drawn as a failed thought.
  bool get _isSynthesisFailed => isSynthesisFailed(widget.note);

  /// A recording that held no speech: shown as a calm note, not as a failure.
  bool get _isSilent =>
      widget.note.state == ThoughtState.failed && isSilentRecordingMessage(widget.note.failureReason);

  @override
  void initState() {
    super.initState();
    _shimmerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    if (widget.note.state == ThoughtState.enqueued) {
      _shimmerController.repeat(reverse: true);
    }
    _shimmerAnimation = Tween<double>(begin: 0.4, end: 1.0).animate(_shimmerController);
  }

  @override
  void didUpdateWidget(covariant ThoughtCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.note.state == ThoughtState.enqueued && !_shimmerController.isAnimating) {
      _shimmerController.repeat(reverse: true);
    } else if (widget.note.state != ThoughtState.enqueued && _shimmerController.isAnimating) {
      _shimmerController.stop();
    }

    if (oldWidget.note.correctedText != widget.note.correctedText && !_isEditing) {
      _editedText = null;
    }
  }

  @override
  void dispose() {
    _shimmerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // One card colour and one line colour for every state: state is told by the chips, not the card.
    const bgColor = AppColors.surface;
    const borderColor = AppColors.borderSubtle;
    final note = widget.note;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: widget.isSelected
              ? Theme.of(context).colorScheme.primary
              : widget.highlighted
                  ? AppColors.accentAction
                  : borderColor,
          width: widget.isSelected ? 2.0 : (widget.highlighted ? 1.5 : 1.0),
        ),
        boxShadow: [
          if (widget.highlighted)
            BoxShadow(color: AppColors.accentAction.withValues(alpha: 0.45), blurRadius: 18, spreadRadius: 1),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: widget.onTap,
          // An explicit long-press action wins; otherwise a long press copies the text.
          onLongPress: widget.onLongPress ?? (_isCopyable && !_isEditing ? () => widget.onCopy!(_currentText) : null),
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header Row (Strictly: [# Number] -> [▶ Play Audio] -> [• Unread Dot] -> Spacer() -> [Copy] -> [🗑️ Delete])
                Row(
                  key: const Key('header_row'),
                  children: [
                    // 1. # Daily Sequence Badge
                    if (widget.sequenceNumber != null)
                      Container(
                        key: const Key('sequence_badge'),
                        margin: const EdgeInsets.only(right: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '#${widget.sequenceNumber.toString().padLeft(2, '0')}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      ),

                    // 2. Play Audio Button; a written note has no recording, so it shows a pen that tells
                    // it was typed (not a button), in the play button's box (Round 6, decision 8), and a
                    // voice thought without one a muted "no longer kept" icon.
                    if (note.isWritten)
                      Tooltip(
                        message: 'Written thought',
                        excludeFromSemantics: true,
                        child: Semantics(
                          label: 'Written thought',
                          child: SizedBox.square(
                            key: const Key('written_note_marker'),
                            dimension: _leadingControlBox,
                            child: Icon(AppIcons.writtenNote, color: _getActionColor(), size: 24),
                          ),
                        ),
                      )
                    else if (note.originalAudioPath != null && note.originalAudioPath!.isNotEmpty)
                      IconButton(
                        key: const Key('play_audio_button'),
                        icon: Icon(
                          widget.isPlaying ? Icons.pause_circle_filled : Icons.play_circle_fill,
                          color: _getActionColor(),
                          size: _playIconSize,
                        ),
                        onPressed: widget.onPlayAudio,
                        tooltip: widget.isPlaying ? 'Pause original audio' : 'Play original audio',
                        padding: EdgeInsets.zero,
                        // The size it has on a phone anyway (the touch-target minimum), on every platform.
                        constraints: const BoxConstraints.tightFor(width: _leadingControlBox, height: _leadingControlBox),
                      )
                    else
                      // A voice thought whose recording was removed (Settings, Keep original recordings):
                      // a muted icon where the play control was; the text stays.
                      Tooltip(
                        message: 'Recording no longer kept',
                        excludeFromSemantics: true,
                        child: Semantics(
                          label: 'Recording no longer kept',
                          child: const Icon(
                            Icons.volume_off_outlined,
                            key: Key('recording_removed_marker'),
                            color: AppColors.textTertiary,
                            size: 24,
                          ),
                        ),
                      ),

                    // 3. Unread Indicator Dot: every thought not yet seen, in any state; it dissolves
                    // when the thought is read and keeps its place so the header does not shift.
                    UnreadDot(
                      unread: !note.isRead,
                      dotKey: const Key('unread_dot'),
                      margin: const EdgeInsets.only(left: 8),
                    ),

                    const Spacer(),

                    // 4. Copy button, next to the delete button, for a thought that has text
                    if (_isCopyable) ...[
                      IconButton(
                        key: const Key('thought_copy_button'),
                        icon: const Icon(Icons.copy_outlined, size: 20),
                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: () => widget.onCopy!(_currentText),
                        tooltip: 'Copy text',
                      ),
                      if (widget.onDelete != null) const SizedBox(width: 16),
                    ],

                    // 5. Delete button (Uniformly rendered in header across all card states)
                    if (widget.onDelete != null)
                      IconButton(
                        key: const Key('delete_note_button'),
                        icon: const Icon(Icons.delete_outline, size: 20),
                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: widget.onDelete,
                        tooltip: 'Delete thought',
                      ),
                  ],
                ),

                const SizedBox(height: 12),

                // Body Section based on ThoughtState
                _buildBodyContent(context),

                const SizedBox(height: 12),

                // Divider separating body and footer
                Divider(
                  height: 1,
                  thickness: 1,
                  color: borderColor.withValues(alpha: 0.25),
                ),
                const SizedBox(height: 8),

                // Footer Row: [Timestamp: DD/MM  HH:MM AM/PM] -> Spacer -> [Status Badge / Edit / Retry]
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    key: const Key('footer_row'),
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text(
                        _formatDate(note.createdAt),
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      _buildFooterActions(context),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The play control and the written-note pen: the accent, muted for a silent recording.
  Color _getActionColor() => _isSilent ? AppColors.textTertiary : AppColors.accentAction;

  /// Footer trailing element. Capture cards never show a folder: thoughts are
  /// only assigned to folders once they are synthesized into a session.
  Widget _buildFooterActions(BuildContext context) {
    final note = widget.note;
    switch (note.state) {
      case ThoughtState.enqueued:
        return _buildStateBadge('⏳ Enqueued', AppColors.accentWarning);
      case ThoughtState.failed:
        if (_isSilent) return const SizedBox.shrink();
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildStateBadge('⚠️ Failed', AppColors.accentError),
            const SizedBox(width: 6),
            _buildRetryButton(const Key('retry_button'), 'Retry', widget.onRetry),
          ],
        );
      case ThoughtState.synthesized:
        final session = widget.synthesizedSessionLabel;
        final onOpen = widget.onOpenSession;
        final badge = _buildStateBadge(
          session != null ? '🧩 Synthesized in $session' : '🧩 Synthesized',
          AppColors.accentCapture,
          trailing: onOpen == null
              ? null
              : const Icon(Icons.chevron_right, size: 14, color: AppColors.accentCapture),
        );
        if (onOpen == null) return KeyedSubtree(key: const Key('synthesized_badge'), child: badge);
        // The session number opens that note in the Synthesis tab.
        return Material(
          color: Colors.transparent,
          child: InkWell(
            key: const Key('synthesized_badge'),
            borderRadius: BorderRadius.circular(20),
            onTap: onOpen,
            child: badge,
          ),
        );
      case ThoughtState.processed:
        final edit = TextButton.icon(
          key: _isEditing ? null : const Key('edit_text_button'),
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
          ),
          icon: const Icon(Icons.edit_outlined, size: 15),
          label: const Text('Edit', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          onPressed: _isEditing ? null : _startEditing,
        );
        // While editing the button is gone but keeps its room, so the card keeps its length.
        final editSlot = _isEditing ? ExcludeSemantics(child: Visibility.maintain(visible: false, child: edit)) : edit;
        if (!_isSynthesisFailed) return editSlot;
        // Synthesis could not write it: the failed chip and the way to try again, then Edit. They
        // wrap onto a second line where the phone is narrow.
        return Wrap(
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          runSpacing: 4,
          children: [
            _buildStateBadge('⚠️ Failed', AppColors.accentError),
            _buildRetryButton(Key('thought_synthesis_retry_${note.id}'), synthesisRetryLabel, widget.onRetrySynthesis),
            editSlot,
          ],
        );
    }
  }

  /// The red button of a failed thought that asks for another go: a failed recording's `Retry`, and
  /// the `Try again` of a thought Synthesis could not write.
  Widget _buildRetryButton(Key key, String label, VoidCallback? onPressed) {
    return ElevatedButton.icon(
      key: key,
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.accentError,
        foregroundColor: AppColors.onAccent,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      icon: const Icon(Icons.refresh, size: 13),
      label: Text(label, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
      onPressed: onPressed,
    );
  }

  Widget _buildStateBadge(String label, Color tint, {Widget? trailing}) {
    final text = Text(
      label,
      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: tint),
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(20),
      ),
      child: trailing == null
          ? text
          : Row(mainAxisSize: MainAxisSize.min, children: [Flexible(child: text), trailing]),
    );
  }

  Widget _buildBodyContent(BuildContext context) {
    final note = widget.note;

    if (note.state == ThoughtState.enqueued) {
      return FadeTransition(
        opacity: _shimmerAnimation,
        child: Row(
          children: [
            const VoiceWaveIndicator(height: 14, bars: 5, color: AppColors.accentWarning),
            const SizedBox(width: 10),
            Text(
              'Transcribing & organizing speech...',
              style: TextStyle(
                fontStyle: FontStyle.italic,
                fontSize: 14,
                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
          ],
        ),
      );
    }

    if (_isSilent) {
      return Text(
        silentRecordingMessage,
        key: const Key('silent_recording_text'),
        style: TextStyle(
          fontSize: 14,
          fontStyle: FontStyle.italic,
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
        ),
      );
    }

    if (note.state == ThoughtState.failed) {
      return Text(
        note.failureReason ?? 'Error processing voice recording.',
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: AppColors.accentError,
        ),
      );
    }

    final body = _buildTextBody(context);
    final failure = _isSynthesisFailed ? describeSynthesisFailure(note.failureReason) : null;
    if (failure == null) return body;
    // What happened, in one line under the text (Round 8, decision 4).
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        body,
        const SizedBox(height: 8),
        Text(
          failure,
          key: Key('thought_synthesis_failure_${note.id}'),
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, height: 1.35, color: AppColors.accentError),
        ),
      ],
    );
  }

  /// The text of a processed or synthesized thought, read or edited in place (Round 6, decision 3).
  Widget _buildTextBody(BuildContext context) {
    final note = widget.note;
    // The read text leaves the editor's caret room at the end of its lines, so the editor wraps it alike.
    final style = _bodyTextStyle(context);
    if (_isEditing) {
      return InPlaceTextEditor(
        fieldKey: const Key('inline_edit_textfield'),
        initialText: _currentText,
        initialCaretOffset: _editCaretOffset,
        style: style,
        onSave: _saveEdit,
        onCancel: _stopEditing,
      );
    }

    final text = Padding(
      padding: const EdgeInsets.only(right: inPlaceCaretMargin),
      child: Text(_currentText, style: style),
    );
    if (note.state == ThoughtState.synthesized && widget.onTapSynthesizedText != null) {
      // Where a waiting thought would start editing, a synthesized one says where it is edited.
      return GestureDetector(
        key: const Key('thought_text_tap_target'),
        behavior: HitTestBehavior.opaque,
        onTap: () {
          widget.onTap?.call();
          widget.onTapSynthesizedText!();
        },
        child: SizedBox(width: double.infinity, child: text),
      );
    }
    if (!_canEditInline) return text;
    // Tap the text to edit it in place, with the caret where it was tapped. The tap also counts as a
    // tap on the card (it marks the thought read); a long press still reaches the card and copies.
    return LayoutBuilder(
      builder: (context, constraints) => GestureDetector(
        key: const Key('thought_text_tap_target'),
        behavior: HitTestBehavior.opaque,
        onTapUp: (details) {
          widget.onTap?.call();
          _startEditing(
            caretOffset: _textOffsetAt(context, details.localPosition, constraints.maxWidth - inPlaceCaretMargin),
          );
        },
        child: SizedBox(width: double.infinity, child: text),
      ),
    );
  }

  String _formatDate(DateTime? date) => date == null ? '' : formatThoughtTimestamp(date);
}

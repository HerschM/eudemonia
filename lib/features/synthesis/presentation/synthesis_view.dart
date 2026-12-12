import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:eudaemonia/features/hints/application/due_hints.dart';
import 'package:eudaemonia/features/hints/domain/hint.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_hierarchy.dart';
import 'package:eudaemonia/features/home/presentation/shell_action_bar.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_cluster.dart';
import 'package:eudaemonia/features/synthesis/presentation/folder_panel.dart';
import 'package:eudaemonia/features/synthesis/presentation/note_copy.dart';
import 'package:eudaemonia/features/synthesis/presentation/note_body.dart';
import 'package:eudaemonia/features/synthesis/presentation/note_row.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_bar.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_filtering.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_notices.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_texts.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';
import 'package:eudaemonia/features/theme/widgets/day_header.dart';
import 'package:eudaemonia/features/theme/widgets/read_on_dwell.dart';

/// The whole Synthesis tab as plain values and callbacks: the bar, the list of notes grouped by
/// day (each a [NoteRow] that opens in place to a [NoteBody]), the notices above it and the
/// folder panel over it. `SynthesisScreen` feeds it from the providers and the preview feeds it
/// from mock data. The bubble of the one hint due ([hint], built by the owner as [hintBubble]) sits
/// where that hint belongs: above the notes, under the banner, under a note or under a note's actions
/// (Round 8, decision 10). Pure presentational widget.
class SynthesisView extends StatelessWidget {
  /// Every note; this widget filters and orders them by [folder] and [triage].
  final List<SynthesisCluster> notes;

  /// The user's folders in list order: a folder inside another directly after it.
  final List<String> folderNames;

  /// Each folder that is inside another, with that folder's name (see `folderParentsOf`).
  final Map<String, String> folderParents;

  /// The selected folder; null is `All notes`. A folder that holds folders lists their notes too.
  final String? folder;
  final SynthesisTriage triage;

  /// Notes listed under the Unread or Read filter stay listed after their read state changes, so
  /// a note being read does not vanish; the screen holds these until the filter or folder changes.
  final Set<String> keptIds;
  final bool readMode;
  final bool panelOpen;
  final bool Function(String clusterId) isOpen;
  final String? highlightedId;

  /// Build every row, not only those near the viewport (while one is being scrolled to).
  final bool buildAll;

  /// Whether this tab is in front: unread notes are read by dwelling only while it is.
  final bool tabActive;
  final bool hasWritingModel;
  final int pendingThoughts;

  final bool synthesisBusy;
  final ScrollController? scrollController;

  /// A key per note's row, for scrolling it into view.
  final Key? Function(String clusterId)? rowKeyFor;

  final VoidCallback onFolderButton;
  final VoidCallback onDismissPanel;
  final void Function(List<String> clusterIds, bool open) onToggleAll;
  final ValueChanged<bool> onReadModeChanged;
  final VoidCallback onSelectAllNotes;
  final ValueChanged<String> onSelectFolder;
  final ValueChanged<SynthesisTriage> onTriageChanged;
  final VoidCallback onManageFolders;
  final VoidCallback onAddFolder;
  final VoidCallback onChooseModel;
  final VoidCallback onSynthesizeNow;
  final ValueChanged<SynthesisCluster> onToggleNote;
  final ValueChanged<String> onNoteRead;
  final void Function(String clusterId, int taskIndex, bool checked) onTaskToggled;
  final ValueChanged<String> onToggleThoughts;
  final void Function(String clusterId, String folder) onFolderChanged;
  final ValueChanged<SynthesisCluster> onStyle;
  final ValueChanged<SynthesisCluster> onEditText;
  final ValueChanged<SynthesisCluster> onMerge;
  final ValueChanged<SynthesisCluster> onDelete;
  final void Function(SynthesisCluster note, SynthesisOriginNote thought) onMoveOut;

  /// The note whose text is being edited in place (at most one), with what is typed so far
  /// ([draftText], kept by the owner so it survives the note being scrolled away or closed).
  final String? editingId;
  final String? draftText;
  final Future<bool> Function(SynthesisCluster note, String text)? onSaveText;
  final VoidCallback? onCancelEdit;
  final ValueChanged<String>? onDraftChanged;

  /// A thought of a note was tapped: go to it in Capture (by its id).
  final ValueChanged<int>? onOpenThought;

  /// The Stop beside a note's `Rewriting…`: stop the rewrite it waits for or is in. Null shows no Stop.
  final ValueChanged<SynthesisCluster>? onStopRewrite;

  /// `Write again` of a note in its own words (see [NoteBody.onWriteAgain]).
  final ValueChanged<SynthesisCluster>? onWriteAgain;

  /// The step and time of the run in progress (`SynthesisRunLine`), told in the banner; null while no
  /// run works.
  final Widget? runLine;

  /// The one hint due and its bubble (see `dueSynthesisHint`); null shows none. Nothing is shown when
  /// the note a hint sits under is not listed.
  final DueHint? hint;
  final Widget? hintBubble;

  const SynthesisView({
    super.key,
    required this.notes,
    required this.folderNames,
    required this.folder,
    required this.triage,
    required this.readMode,
    required this.panelOpen,
    required this.isOpen,
    required this.hasWritingModel,
    required this.pendingThoughts,
    required this.synthesisBusy,
    required this.onFolderButton,
    required this.onDismissPanel,
    required this.onToggleAll,
    required this.onReadModeChanged,
    required this.onSelectAllNotes,
    required this.onSelectFolder,
    required this.onTriageChanged,
    required this.onManageFolders,
    required this.onAddFolder,
    required this.onChooseModel,
    required this.onSynthesizeNow,
    required this.onToggleNote,
    required this.onNoteRead,
    required this.onTaskToggled,
    required this.onToggleThoughts,
    required this.onFolderChanged,
    required this.onStyle,
    required this.onEditText,
    required this.onMerge,
    required this.onDelete,
    required this.onMoveOut,
    this.folderParents = const {},
    this.editingId,
    this.draftText,
    this.onSaveText,
    this.onCancelEdit,
    this.onDraftChanged,
    this.onOpenThought,
    this.onStopRewrite,
    this.onWriteAgain,
    this.runLine,
    this.hint,
    this.hintBubble,
    this.keptIds = const {},
    this.highlightedId,
    this.buildAll = false,
    this.tabActive = true,
    this.scrollController,
    this.rowKeyFor,
  });

  @override
  Widget build(BuildContext context) {
    final visible = visibleNotes(notes, folder: folder, triage: triage, keep: keptIds, parents: folderParents);
    final visibleIds = [for (final n in visible) n.clusterId];
    final allOpen = visible.isNotEmpty && visible.every((n) => isOpen(n.clusterId));

    // Everything above the notes, then one entry per day header and per note.
    final place = hintBubble == null || hint == null ? null : _hintPlace(hint!.hint);
    Widget aboveList(Widget bubble) => Padding(padding: const EdgeInsets.only(bottom: 10), child: bubble);
    final leading = <Widget>[
      if (place == _HintPlace.top) aboveList(hintBubble!),
      if (!hasWritingModel) ChooseWritingModelCard(onChoose: onChooseModel),
      if (pendingThoughts > 0)
        PendingThoughtsBanner(
          pendingThoughts: pendingThoughts,
          busy: synthesisBusy,
          onSynthesizeNow: onSynthesizeNow,
          runLine: runLine,
        ),
      if (place == _HintPlace.underBanner) aboveList(hintBubble!),
      if (visible.isEmpty)
        EmptySynthesisState(pendingThoughts: pendingThoughts, busy: synthesisBusy, onSynthesizeNow: onSynthesizeNow),
    ];
    final entries = <Object>[];
    DateTime? currentDay;
    for (final note in visible) {
      if (currentDay != note.sessionDay) {
        currentDay = note.sessionDay;
        entries.add(dayHeaderLabel(currentDay));
      }
      entries.add(note);
    }

    final list = ListView.builder(
      controller: scrollController,
      // While a note is scrolled to, all of them exist so it can be found wherever it is.
      scrollCacheExtent: buildAll ? const ScrollCacheExtent.pixels(1e7) : null,
      // The bottom padding keeps the last note clear of the floating record capsule (as on Capture).
      padding: EdgeInsets.fromLTRB(16, 8, 16, shellActionBarClearanceOf(context) + 20),
      itemCount: leading.length + entries.length,
      itemBuilder: (context, index) {
        if (index < leading.length) return leading[index];
        final entry = entries[index - leading.length];
        if (entry is String) return DayHeader(label: entry);
        return _buildRow(context, entry as SynthesisCluster);
      },
    );

    return Container(
      color: AppColors.background,
      child: Column(
        children: [
          SynthesisBar(
            folderLabel: synthesisViewTitle(folder, triage),
            readMode: readMode,
            allOpen: allOpen,
            onFolderTap: onFolderButton,
            onToggleAll: () => onToggleAll(visibleIds, !allOpen),
            onReadModeChanged: onReadModeChanged,
          ),
          Expanded(
            child: FolderPanelOverlay(
              open: panelOpen,
              onDismiss: onDismissPanel,
              panel: FolderPanel(
                triage: triage,
                onTriageChanged: onTriageChanged,
                selectedFolder: folder,
                totalCount: notes.length,
                totalUnread: notes.where((n) => n.isUnread).length,
                folders: folderCounts(notes, folderNames, parents: folderParents),
                onSelectAll: onSelectAllNotes,
                onSelectFolder: onSelectFolder,
                onManageFolders: onManageFolders,
                onAddFolder: onAddFolder,
              ),
              child: list,
            ),
          ),
        ],
      ),
    );
  }

  /// Whether the list can hold notes of more than one folder: under `All notes`, and under a
  /// folder that holds folders. Each row then names its note's folder.
  bool get _listMixesFolders {
    final selected = folder?.toLowerCase();
    return selected == null || folderParents.values.any((parent) => parent.toLowerCase() == selected);
  }

  Widget _buildRow(BuildContext context, SynthesisCluster note) {
    final id = note.clusterId;
    final open = isOpen(id);
    final editing = editingId == id && onSaveText != null && onCancelEdit != null;
    final tone = note.isReprocessing
        ? NoteRowTone.rewriting
        : (note.isActionExtracted ? NoteRowTone.synthesized : NoteRowTone.processed);
    final place = hintBubble == null || hint == null || hint!.noteId != id ? null : _hintPlace(hint!.hint);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Only an opened note can be read by staying on it: a title alone has not been read.
          ReadOnDwell(
            key: rowKeyFor?.call(id),
            enabled: note.isUnread && open,
            active: tabActive,
            onRead: () => onNoteRead(id),
            child: NoteRow(
              clusterId: id,
              number: note.sequenceNumber,
              title: noteListTitle(note.synthesizedContent),
              timeLabel: formatNoteTime(note.sessionStart),
              unread: note.isUnread,
              folderLabel: _listMixesFolders ? folderPathLabel(note.folder, folderParents) : null,
              rewriting: note.isReprocessing,
              animateRewriting: synthesisBusy,
              onStopRewrite: note.isReprocessing && onStopRewrite != null ? () => onStopRewrite!(note) : null,
              tone: tone,
              open: open,
              highlighted: highlightedId == id,
              onTap: () => onToggleNote(note),
              onLongPress: () => copyNote(context, note),
              // A tap anywhere on an opened note that is still unread reads it (a control takes its own tap).
              body: open
                  ? GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: note.isUnread ? () => onNoteRead(id) : null,
                      child: NoteBody(
                        note: note,
                        editMode: !readMode,
                        folderNames: folderNames,
                        folderParents: folderParents,
                        canMerge: notes.length > 1,
                        onTaskToggled: (index, checked) => onTaskToggled(id, index, checked),
                        onToggleThoughts: () => onToggleThoughts(id),
                        onFolderChanged: (name) => onFolderChanged(id, name),
                        onStyle: () => onStyle(note),
                        onEditText: () => onEditText(note),
                        onMerge: () => onMerge(note),
                        onDelete: () => onDelete(note),
                        onMoveOut: (thought) => onMoveOut(note, thought),
                        editing: editing,
                        draftText: draftText,
                        onSaveText: editing ? (text) => onSaveText!(note, text) : null,
                        onCancelEdit: onCancelEdit,
                        onDraftChanged: onDraftChanged,
                        onOpenThought: onOpenThought,
                        onWriteAgain: onWriteAgain == null ? null : () => onWriteAgain!(note),
                        actionsHint: place == _HintPlace.underActions ? hintBubble : null,
                      ),
                    )
                  : null,
            ),
          ),
          if (place == _HintPlace.underNote) Padding(padding: const EdgeInsets.only(top: 6), child: hintBubble),
        ],
      ),
    );
  }
}

/// Where the bubble of a hint of Synthesis sits.
enum _HintPlace {
  /// First of the list, directly under the bar with the `Read | Edit` control.
  top,

  /// Directly under the banner of the thoughts that wait.
  underBanner,

  /// Directly under the card of the note it names.
  underNote,

  /// Directly under the actions of the open note it names.
  underActions,
}

_HintPlace? _hintPlace(Hint hint) => switch (hint) {
      Hint.editHasMore || Hint.mergeNotes || Hint.workLine => _HintPlace.top,
      Hint.automaticSynthesis => _HintPlace.underBanner,
      Hint.firstNote || Hint.folderDescription || Hint.unreadDot => _HintPlace.underNote,
      Hint.editOptions => _HintPlace.underActions,
      Hint.firstThought || Hint.appWasClosed => null,
    };

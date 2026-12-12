import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/features/hints/application/hint_store.dart';
import 'package:eudaemonia/features/hints/domain/hint.dart';
import 'package:eudaemonia/features/hints/presentation/hint_bubble.dart';
import 'package:eudaemonia/features/hints/presentation/hint_texts.dart';
import 'package:eudaemonia/features/settings/presentation/folder_editor_sheet.dart';
import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_settings.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';

/// The bubble of [hint] as a screen shows it: its words (with what they need of the app, the settings
/// of automatic synthesis now, the thoughts of the first note and whether the `Merge` chip is there), a
/// tap that dismisses it for good, a small `Got it` at its lower right that does the same, and what its
/// other buttons do: `Save` of the line about work keeps it as the person's description of Work
/// (`describeWork`), `Edit description` opens the editor of the folder the note was moved to
/// ([movedToFolder]); `Not now` only dismisses. The line about work has no `Got it`: it has `Not now`.
class ConnectedHintBubble extends ConsumerWidget {
  final Hint hint;

  /// For [Hint.firstNote]: how many thoughts that note was written from.
  final int thoughtsInNote;

  /// For [Hint.editOptions]: whether the `Merge` chip is on the row of actions (two or more notes).
  final bool canMerge;

  /// For [Hint.folderDescription]: the folder the note was moved to.
  final String? movedToFolder;

  /// Called after the bubble was dismissed, whichever way (a tap, a button).
  final VoidCallback? onDismissed;

  const ConnectedHintBubble({
    super.key,
    required this.hint,
    this.thoughtsInNote = 2,
    this.canMerge = true,
    this.movedToFolder,
    this.onDismissed,
  });

  /// The key of the bubble of [hint].
  static Key keyOf(Hint hint) => Key('hint_${hint.id}');

  /// The key of the `Got it` of the bubble of [hint].
  static Key gotItKeyOf(Hint hint) => Key('hint_got_it_${hint.id}');

  static const Key editDescriptionKey = Key('hint_edit_description');
  static const Key workLineFieldKey = Key('hint_work_line_field');
  static const Key workLineSaveKey = Key('hint_work_line_save');
  static const Key workLineNotNowKey = Key('hint_work_line_not_now');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = hint == Hint.automaticSynthesis ? ref.watch(synthesisSettingsProvider) : null;
    final text = hintText(
      hint,
      thoughtsInNote: thoughtsInNote,
      mergeChipShown: canMerge,
      noteThreshold: settings?.noteThreshold ?? 3,
      inactivityMinutes: settings?.inactivityMinutes ?? 15,
    );
    void dismiss() {
      ref.read(dismissedHintsProvider.notifier).dismiss(hint);
      onDismissed?.call();
    }

    final gotIt = HintButton(key: gotItKeyOf(hint), label: gotItLabel);
    return switch (hint) {
      Hint.workLine => HintBubble(
          key: keyOf(hint),
          text: text,
          onDismiss: dismiss,
          field: const HintField(key: workLineFieldKey, hintText: workLineFieldHint, maxLength: maxWorkLineLength),
          buttons: [
            HintButton(
              key: workLineSaveKey,
              label: workLineSaveLabel,
              onPressed: (typed) {
                final line = cleanWorkLine(typed);
                if (line.isNotEmpty) unawaited(ref.read(foldersProvider.notifier).describeWork(line));
              },
            ),
            const HintButton(key: workLineNotNowKey, label: workLineNotNowLabel),
          ],
        ),
      Hint.folderDescription => HintBubble(
          key: keyOf(hint),
          text: text,
          onDismiss: dismiss,
          buttons: [
            HintButton(
              key: editDescriptionKey,
              label: editDescriptionLabel,
              onPressed: (_) => _editDescription(context, ref),
            ),
            gotIt,
          ],
        ),
      _ => HintBubble(key: keyOf(hint), text: text, onDismiss: dismiss, buttons: [gotIt]),
    };
  }

  /// Opens the editor of the folder the note was moved to; nothing when that folder is gone since.
  void _editDescription(BuildContext context, WidgetRef ref) {
    final name = movedToFolder;
    final folder = ref.read(foldersProvider).where((f) => f.name == name).firstOrNull;
    if (folder != null) unawaited(FolderEditorSheet.show(context, folder: folder));
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/features/home/application/shell_state.dart';
import 'package:eudaemonia/features/home/presentation/edit_commit_bar.dart';

/// Lays [child] (the pages) out above the [EditCommitBar] of the active in-place edit
/// ([activeInPlaceEditProvider]): while an edit is open the pages end where the bar begins, so
/// their list scrolls the caret clear of it, and the bar sits on the keyboard (the Scaffold body
/// this frame is put in ends there) or at the bottom of the screen. [below], when given, goes under
/// the bar (the bubbles during a recording). Without an edit [child] has the whole height; its
/// element is kept either way, so opening an edit never rebuilds the pages from scratch.
class EditCommitFrame extends ConsumerWidget {
  final Widget child;
  final Widget? below;

  const EditCommitFrame({super.key, required this.child, this.below});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final edit = ref.watch(activeInPlaceEditProvider);
    return Column(
      children: [
        Expanded(
          // The bar takes the room of the system navigation area; the pages must not leave it again.
          child: MediaQuery.removePadding(context: context, removeBottom: edit != null, child: child),
        ),
        if (edit != null)
          SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                EditCommitBar(onCancel: edit.cancel, onSave: edit.save),
                ?below,
              ],
            ),
          ),
      ],
    );
  }
}

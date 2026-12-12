import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The two stages of the navigation shell, in tab order.
enum ShellTab { capture, synthesis }

/// Which tab the shell shows. Null while no shell hosts the screens (isolated screens in tests).
class SelectedShellTabNotifier extends Notifier<ShellTab?> {
  @override
  ShellTab? build() => null;

  void select(ShellTab tab) => state = tab;
}

final selectedShellTabProvider =
    NotifierProvider<SelectedShellTabNotifier, ShellTab?>(SelectedShellTabNotifier.new);

/// Whether [tab] is the one in front of the user. True for every tab when there is no shell,
/// so a screen shown on its own behaves as the visible one.
final shellTabActiveProvider = Provider.family<bool, ShellTab>((ref, tab) {
  final selected = ref.watch(selectedShellTabProvider);
  return selected == null || selected == tab;
});

/// A request to bring one synthesis session into view, by `clusterId`: set when the user taps the
/// session number on a Capture card, consumed (and cleared) by the Synthesis screen. The shell
/// switches to the Synthesis tab while a request is pending. A request may also ask for the text editor
/// of that note to open (the `Open note` of the message about a thought that is part of a note, Round 8,
/// answer r8-04): [editTextRequested], read by the Synthesis screen before it clears the request.
class SynthesisFocusRequestNotifier extends Notifier<String?> {
  bool _editText = false;

  @override
  String? build() => null;

  /// Whether the pending request also asks for the note's text editor to open.
  bool get editTextRequested => state != null && _editText;

  void request(String clusterId, {bool editText = false}) {
    _editText = editText;
    state = clusterId;
  }

  void clear() {
    _editText = false;
    state = null;
  }
}

final synthesisFocusRequestProvider =
    NotifierProvider<SynthesisFocusRequestNotifier, String?>(SynthesisFocusRequestNotifier.new);

/// A request to bring one thought into view on the Capture screen, by note id: set when the user
/// taps a raw thought inside a Synthesis note or a thought in the search results, consumed (and
/// cleared) by the Capture screen. The shell switches to the Capture tab while a request is pending.
class CaptureFocusRequestNotifier extends Notifier<int?> {
  @override
  int? build() => null;

  void request(int noteId) => state = noteId;

  void clear() => state = null;
}

final captureFocusRequestProvider =
    NotifierProvider<CaptureFocusRequestNotifier, int?>(CaptureFocusRequestNotifier.new);

/// A text being edited in place (a thought on Capture, a note's text on Synthesis), as the shell's
/// Save / Cancel bar sees it: [save] and [cancel] do what that editor's owner does on Save and Cancel.
class InPlaceEdit {
  final VoidCallback save;
  final VoidCallback cancel;

  InPlaceEdit({required this.save, required this.cancel});
}

/// The in-place edit that is open, if any. Transient UI state: an editor registers itself when it
/// opens and is cleared when it closes or goes away. One at a time: while one is active, another
/// is refused.
class ActiveInPlaceEditNotifier extends Notifier<InPlaceEdit?> {
  @override
  InPlaceEdit? build() => null;

  /// Makes [edit] the active one. False, and nothing changes, while another edit is active.
  bool begin(InPlaceEdit edit) {
    if (state != null && !identical(state, edit)) return false;
    state = edit;
    return true;
  }

  /// Clears [edit] if it is the active one (a later edit is left alone). Safe after the container
  /// went away: an editor disposed with the app has nothing left to clear.
  void end(InPlaceEdit edit) {
    if (!ref.mounted || !identical(state, edit)) return;
    state = null;
  }
}

final activeInPlaceEditProvider =
    NotifierProvider<ActiveInPlaceEditNotifier, InPlaceEdit?>(ActiveInPlaceEditNotifier.new);

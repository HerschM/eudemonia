import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_filtering.dart';

/// A request to show the Synthesis tab under one triage choice, such as `Unread` (Round 8, decision 5:
/// the `View` of the message that counts the notes not read yet): set from outside the screen,
/// consumed (and cleared) by the Synthesis screen, which lists every folder under it. The shell
/// switches to the Synthesis tab while one is pending.
class SynthesisTriageRequestNotifier extends Notifier<SynthesisTriage?> {
  @override
  SynthesisTriage? build() => null;

  void request(SynthesisTriage triage) => state = triage;

  void clear() => state = null;
}

final synthesisTriageRequestProvider =
    NotifierProvider<SynthesisTriageRequestNotifier, SynthesisTriage?>(SynthesisTriageRequestNotifier.new);

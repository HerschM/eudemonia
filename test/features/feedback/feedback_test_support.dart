import 'package:eudaemonia/core/platform/mail_composer.dart';
import 'package:eudaemonia/features/feedback/application/feedback_ask_store.dart';

/// Whether the card that asks for feedback was answered, in memory, so a screen test never touches shared
/// preferences. Starts as [answered] (not answered: a user who has not seen the card).
class MemoryFeedbackAskStore implements FeedbackAskStore {
  bool answered;
  int saves = 0;

  MemoryFeedbackAskStore({this.answered = false});

  @override
  Future<bool> loadAnswered() async => answered;

  @override
  Future<void> saveAnswered() async {
    saves++;
    answered = true;
  }
}

/// Keeps the drafts it was handed instead of opening a mail app; [result] is whether a mail app took them.
class RecordingMailComposer implements MailComposer {
  final List<({String to, String subject, String body})> calls = [];
  bool result;

  RecordingMailComposer({this.result = true});

  @override
  Future<bool> compose({required String to, required String subject, String body = ''}) async {
    calls.add((to: to, subject: subject, body: body));
    return result;
  }
}

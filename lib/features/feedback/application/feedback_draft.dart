import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The words typed in the card that asks for feedback (TASK-164, the user, 2026-12-14). They live here, not in
/// the card: the card goes while a thought is recorded or transcribed, moves under a newer thought and is
/// shown on both screens, and what was typed must be there each time. The one controller is the field of
/// every card that is shown; it is freed with the app's providers.
final feedbackDraftProvider = Provider<TextEditingController>((ref) {
  final controller = TextEditingController();
  ref.onDispose(controller.dispose);
  return controller;
});

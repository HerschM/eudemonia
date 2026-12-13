import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eudaemonia/core/logger/app_logger.dart';

/// Durable storage for whether the card that asks for feedback has been answered.
abstract class FeedbackAskStore {
  /// Whether the person has answered the card, by `Send` or `Not now`; false when nothing was ever stored.
  /// Throws when the storage cannot be read.
  Future<bool> loadAnswered();
  Future<void> saveAnswered();
}

/// Keeps the answer in the phone's shared preferences: one flag under one key.
class SharedPreferencesFeedbackAskStore implements FeedbackAskStore {
  static const key = 'feedback.ask.answered';

  @override
  Future<bool> loadAnswered() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(key) ?? false;
  }

  @override
  Future<void> saveAnswered() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, true);
  }
}

final feedbackAskStoreProvider = Provider<FeedbackAskStore>((ref) => SharedPreferencesFeedbackAskStore());

/// Whether the card that asks for feedback has been answered: null until the store has been read (nothing is
/// due until then), then true or false. Answered, by `Send` or `Not now`, it never returns; the `Send
/// feedback` link in Settings stays as it is.
class FeedbackAskAnswered extends Notifier<bool?> {
  @override
  bool? build() {
    unawaited(_load());
    return null;
  }

  Future<void> _load() async {
    try {
      final stored = await ref.read(feedbackAskStoreProvider).loadAnswered();
      if (!ref.mounted) return;
      // An answer given while the store was being read is not taken back.
      state = stored || state == true;
    } catch (e) {
      if (!ref.mounted) return;
      ref.read(appLoggerProvider).warning('[Feedback] Could not read whether the feedback card was answered; showing none: $e');
      // Unreadable storage must not bring the card back on every start.
      state = true;
    }
  }

  /// Answers the card for good: it is gone at once, and the answer is kept.
  void markAnswered() {
    if (state == true) return;
    state = true;
    unawaited(_save());
  }

  Future<void> _save() async {
    try {
      await ref.read(feedbackAskStoreProvider).saveAnswered();
    } catch (e) {
      if (!ref.mounted) return;
      ref.read(appLoggerProvider).warning('[Feedback] Could not save that the feedback card was answered: $e');
    }
  }
}

final feedbackAskAnsweredProvider = NotifierProvider<FeedbackAskAnswered, bool?>(FeedbackAskAnswered.new);

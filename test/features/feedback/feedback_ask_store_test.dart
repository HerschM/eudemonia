import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eudaemonia/core/logger/app_logger.dart';
import 'package:eudaemonia/features/feedback/application/feedback_ask_store.dart';

class _MemoryStore implements FeedbackAskStore {
  bool stored;
  int saves = 0;

  _MemoryStore({this.stored = false});

  @override
  Future<bool> loadAnswered() async => stored;

  @override
  Future<void> saveAnswered() async {
    saves++;
    stored = true;
  }
}

class _BrokenStore implements FeedbackAskStore {
  @override
  Future<bool> loadAnswered() async => throw StateError('storage unreadable');

  @override
  Future<void> saveAnswered() async => throw StateError('storage unwritable');
}

class _UnwritableStore implements FeedbackAskStore {
  @override
  Future<bool> loadAnswered() async => false;

  @override
  Future<void> saveAnswered() async => throw StateError('storage unwritable');
}

/// Answers only when told to, so a test can answer the card while the stored answer is still being read.
class _SlowStore implements FeedbackAskStore {
  final completer = Completer<bool>();
  int saves = 0;

  @override
  Future<bool> loadAnswered() => completer.future;

  @override
  Future<void> saveAnswered() async => saves++;
}

class _RecordingLogger extends AppLogger {
  final List<String> warnings = [];

  @override
  Future<void> warning(String message) async => warnings.add(message);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _RecordingLogger logger;

  ProviderContainer build(FeedbackAskStore store) {
    logger = _RecordingLogger();
    final container = ProviderContainer(overrides: [
      feedbackAskStoreProvider.overrideWithValue(store),
      appLoggerProvider.overrideWithValue(logger),
    ]);
    addTearDown(container.dispose);
    return container;
  }

  bool? read(ProviderContainer c) => c.read(feedbackAskAnsweredProvider);
  Future<void> settle() => Future<void>.delayed(Duration.zero);

  group('the SharedPreferences store', () {
    test('keeps the answer as one flag under one key', () async {
      SharedPreferences.setMockInitialValues({});
      await SharedPreferencesFeedbackAskStore().saveAnswered();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('feedback.ask.answered'), isTrue);
    });

    test('nothing stored reads as not answered', () async {
      SharedPreferences.setMockInitialValues({});
      expect(await SharedPreferencesFeedbackAskStore().loadAnswered(), isFalse);
    });

    test('round trip', () async {
      SharedPreferences.setMockInitialValues({});
      final store = SharedPreferencesFeedbackAskStore();
      expect(await store.loadAnswered(), isFalse);
      await store.saveAnswered();
      expect(await store.loadAnswered(), isTrue);
    });

    test('a stored answer is read', () async {
      SharedPreferences.setMockInitialValues({'feedback.ask.answered': true});
      expect(await SharedPreferencesFeedbackAskStore().loadAnswered(), isTrue);
      SharedPreferences.setMockInitialValues({'feedback.ask.answered': false});
      expect(await SharedPreferencesFeedbackAskStore().loadAnswered(), isFalse);
    });
  });

  group('whether the card was answered', () {
    test('is null until the store answers, then what it holds', () async {
      final c = build(_MemoryStore());
      expect(read(c), isNull);
      await settle();
      expect(read(c), isFalse);
    });

    test('reads an answer given in an earlier run', () async {
      final c = build(_MemoryStore(stored: true));
      expect(read(c), isNull);
      await settle();
      expect(read(c), isTrue);
    });

    test('answering holds true at once and saves it', () async {
      final store = _MemoryStore();
      final c = build(store);
      read(c);
      await settle();
      c.read(feedbackAskAnsweredProvider.notifier).markAnswered();
      expect(read(c), isTrue, reason: 'at once, before the save is done');
      await settle();
      expect(store.stored, isTrue);
      expect(store.saves, 1);
    });

    test('answering twice saves once', () async {
      final store = _MemoryStore();
      final c = build(store);
      read(c);
      await settle();
      final notifier = c.read(feedbackAskAnsweredProvider.notifier);
      notifier.markAnswered();
      notifier.markAnswered();
      await settle();
      expect(store.saves, 1);
    });

    test('an answer given while the store is still being read is not taken back', () async {
      final store = _SlowStore();
      final c = build(store);
      read(c);
      c.read(feedbackAskAnsweredProvider.notifier).markAnswered();
      expect(read(c), isTrue);
      store.completer.complete(false);
      await settle();
      expect(read(c), isTrue);
      expect(store.saves, 1);
    });

    test('a store that cannot be read holds true: the card is never shown on an error, and a warning is logged',
        () async {
      final c = build(_BrokenStore());
      expect(read(c), isNull);
      await settle();
      expect(read(c), isTrue);
      expect(logger.warnings, hasLength(1));
      expect(logger.warnings.single, contains('storage unreadable'));
    });

    test('a store that cannot be written keeps the answer in memory and logs a warning', () async {
      final c = build(_UnwritableStore());
      read(c);
      await settle();
      c.read(feedbackAskAnsweredProvider.notifier).markAnswered();
      await settle();
      expect(read(c), isTrue);
      expect(logger.warnings, hasLength(1));
      expect(logger.warnings.single, contains('storage unwritable'));
    });
  });
}

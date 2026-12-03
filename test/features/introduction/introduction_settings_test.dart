import 'dart:async';

import 'package:eudaemonia/features/introduction/application/introduction_settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemoryStore implements IntroductionSettingsStore {
  IntroductionSettings stored;
  int saves = 0;

  _MemoryStore([this.stored = const IntroductionSettings()]);

  @override
  Future<IntroductionSettings> load() async => stored.copyWith(loaded: true);

  @override
  Future<void> save(IntroductionSettings settings) async {
    saves++;
    stored = settings;
  }
}

class _BrokenStore implements IntroductionSettingsStore {
  @override
  Future<IntroductionSettings> load() async => throw StateError('disk unreadable');

  @override
  Future<void> save(IntroductionSettings settings) async => throw StateError('disk unwritable');
}

/// Loads only when told to, so a test can change a setting while the stored value is still being read.
class _SlowStore implements IntroductionSettingsStore {
  final completer = Completer<IntroductionSettings>();

  @override
  Future<IntroductionSettings> load() => completer.future;

  @override
  Future<void> save(IntroductionSettings settings) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  ProviderContainer build(IntroductionSettingsStore store) {
    final container = ProviderContainer(overrides: [introductionSettingsStoreProvider.overrideWithValue(store)]);
    addTearDown(container.dispose);
    return container;
  }

  IntroductionSettings read(ProviderContainer c) => c.read(introductionSettingsProvider);

  test('defaults: not seen, not loaded until the store answers', () async {
    final c = build(_MemoryStore());
    expect(read(c).seen, isFalse);
    expect(read(c).loaded, isFalse);
    await Future<void>.delayed(Duration.zero);
    expect(read(c).loaded, isTrue);
    expect(read(c).seen, isFalse);
  });

  test('markSeen saves', () async {
    final store = _MemoryStore();
    final c = build(store);
    await Future<void>.delayed(Duration.zero);
    c.read(introductionSettingsProvider.notifier).markSeen();
    await Future<void>.delayed(Duration.zero);
    expect(read(c).seen, isTrue);
    expect(store.saves, 1);
    expect(store.stored.seen, isTrue);
  });

  test('the stored value is loaded', () async {
    final c = build(_MemoryStore(const IntroductionSettings(seen: true)));
    c.read(introductionSettingsProvider);
    await Future<void>.delayed(Duration.zero);
    expect(read(c).seen, isTrue);
    expect(read(c).loaded, isTrue);
  });

  test('a load failure counts as seen so the introduction is not shown on every start', () async {
    final c = build(_BrokenStore());
    c.read(introductionSettingsProvider);
    await Future<void>.delayed(Duration.zero);
    expect(read(c).loaded, isTrue);
    expect(read(c).seen, isTrue);
  });

  test('a change made before the load finishes wins over the loaded value', () async {
    final store = _SlowStore();
    final c = build(store);
    c.read(introductionSettingsProvider);
    c.read(introductionSettingsProvider.notifier).markSeen();
    store.completer.complete(const IntroductionSettings());
    await Future<void>.delayed(Duration.zero);
    expect(read(c).seen, isTrue);
    expect(read(c).loaded, isTrue);
  });

  test('the SharedPreferences store round-trips the flag', () async {
    SharedPreferences.setMockInitialValues({});
    final store = SharedPreferencesIntroductionSettingsStore();
    expect((await store.load()).seen, isFalse);
    await store.save(const IntroductionSettings(seen: true));
    expect((await store.load()).seen, isTrue);
  });
}

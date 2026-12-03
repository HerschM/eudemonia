import 'dart:async';

import 'package:eudaemonia/features/home/application/first_run_step.dart';
import 'package:eudaemonia/features/introduction/application/introduction_settings.dart';
import 'package:eudaemonia/features/models/application/model_settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../models/model_test_doubles.dart';

class _MemoryIntroductionStore implements IntroductionSettingsStore {
  final bool seen;
  final Completer<void>? gate;

  _MemoryIntroductionStore({this.seen = false, this.gate});

  @override
  Future<IntroductionSettings> load() async {
    await gate?.future;
    return IntroductionSettings(seen: seen, loaded: true);
  }

  @override
  Future<void> save(IntroductionSettings settings) async {}
}

void main() {
  ProviderContainer build({bool seen = false, bool setupShown = false, Completer<void>? gate}) {
    final container = ProviderContainer(overrides: [
      introductionSettingsStoreProvider.overrideWithValue(_MemoryIntroductionStore(seen: seen, gate: gate)),
      modelSettingsStoreProvider.overrideWithValue(InMemoryModelSettingsStore(stored: ModelSettings(setupShown: setupShown))),
    ]);
    addTearDown(container.dispose);
    return container;
  }

  Future<void> loaded() => Future<void>.delayed(Duration.zero);

  test('undecided until both settings are loaded', () async {
    final gate = Completer<void>();
    final c = build(gate: gate);
    expect(c.read(firstRunStepProvider), FirstRunStep.undecided);
    await loaded();
    expect(c.read(firstRunStepProvider), FirstRunStep.undecided, reason: 'the introduction settings are still loading');
    gate.complete();
    await loaded();
    expect(c.read(firstRunStepProvider), FirstRunStep.introduction);
  });

  test('a fresh install gets the introduction', () async {
    final c = build();
    c.read(firstRunStepProvider);
    await loaded();
    expect(c.read(firstRunStepProvider), FirstRunStep.introduction);
  });

  test('an install that has seen it goes to the app', () async {
    final c = build(seen: true);
    c.read(firstRunStepProvider);
    await loaded();
    expect(c.read(firstRunStepProvider), FirstRunStep.app);
  });

  test('an existing install already offered the model setup goes to the app', () async {
    final c = build(setupShown: true);
    c.read(firstRunStepProvider);
    await loaded();
    expect(c.read(firstRunStepProvider), FirstRunStep.app);
  });

  test('finishing moves from the introduction to the app', () async {
    final c = build();
    c.read(firstRunStepProvider);
    await loaded();
    c.read(introductionSettingsProvider.notifier).markSeen();
    expect(c.read(firstRunStepProvider), FirstRunStep.app);
  });
}

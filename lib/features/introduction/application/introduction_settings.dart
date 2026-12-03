import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eudaemonia/core/logger/app_logger.dart';

/// What the app remembers about the first-run introduction: only whether it has been shown.
class IntroductionSettings {
  /// The introduction was finished or skipped once; it is not shown again by itself.
  final bool seen;

  /// The stored value has been read; until then [seen] is a default.
  final bool loaded;

  const IntroductionSettings({this.seen = false, this.loaded = false});

  IntroductionSettings copyWith({bool? seen, bool? loaded}) =>
      IntroductionSettings(seen: seen ?? this.seen, loaded: loaded ?? this.loaded);
}

/// Durable storage for [IntroductionSettings].
abstract class IntroductionSettingsStore {
  /// The stored settings, or the defaults when nothing was stored yet.
  Future<IntroductionSettings> load();
  Future<void> save(IntroductionSettings settings);
}

/// Keeps the settings in the phone's shared preferences.
class SharedPreferencesIntroductionSettingsStore implements IntroductionSettingsStore {
  static const _seenKey = 'introduction.seen';

  @override
  Future<IntroductionSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    return IntroductionSettings(seen: prefs.getBool(_seenKey) ?? false, loaded: true);
  }

  @override
  Future<void> save(IntroductionSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_seenKey, settings.seen);
  }
}

final introductionSettingsStoreProvider = Provider<IntroductionSettingsStore>(
  (ref) => SharedPreferencesIntroductionSettingsStore(),
);

/// Holds [IntroductionSettings] and saves every change.
class IntroductionSettingsNotifier extends Notifier<IntroductionSettings> {
  bool _changedBeforeLoad = false;

  @override
  IntroductionSettings build() {
    unawaited(_load());
    return const IntroductionSettings();
  }

  Future<void> _load() async {
    try {
      final stored = await ref.read(introductionSettingsStoreProvider).load();
      if (!ref.mounted) return;
      state = _changedBeforeLoad ? state.copyWith(loaded: true) : stored.copyWith(loaded: true);
    } catch (e) {
      if (!ref.mounted) return;
      ref.read(appLoggerProvider).warning('[Introduction] Could not load introduction settings; skipping it: $e');
      // Unreadable storage must not show the introduction on every start.
      state = state.copyWith(loaded: true, seen: true);
    }
  }

  /// Remembers that the introduction was finished or skipped.
  void markSeen() {
    _changedBeforeLoad = true;
    state = state.copyWith(seen: true);
    unawaited(_save(state));
  }

  Future<void> _save(IntroductionSettings settings) async {
    try {
      await ref.read(introductionSettingsStoreProvider).save(settings);
    } catch (e) {
      if (!ref.mounted) return;
      ref.read(appLoggerProvider).warning('[Introduction] Could not save introduction settings: $e');
    }
  }
}

final introductionSettingsProvider = NotifierProvider<IntroductionSettingsNotifier, IntroductionSettings>(
  IntroductionSettingsNotifier.new,
);

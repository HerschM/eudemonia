import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eudaemonia/core/logger/app_logger.dart';

/// Durable storage for whether this phone's Google backup may include the user's notes and settings.
abstract class AndroidBackupStore {
  Future<bool?> load();
  Future<void> save(bool enabled);
}

class SharedPreferencesAndroidBackupStore implements AndroidBackupStore {
  /// The native backup agent reads the same value as `flutter.` + this key from
  /// `FlutterSharedPreferences` (`BackupPolicy.PREFERENCE_KEY`).
  static const key = 'backup.androidBackupEnabled';

  @override
  Future<bool?> load() async => (await SharedPreferences.getInstance()).getBool(key);

  @override
  Future<void> save(bool enabled) async => (await SharedPreferences.getInstance()).setBool(key, enabled);
}

final androidBackupStoreProvider = Provider<AndroidBackupStore>((ref) => SharedPreferencesAndroidBackupStore());

/// Whether Android's cloud backup carries the database and the settings. Off by default: nothing
/// leaves the phone unless the user chooses it. A direct copy to a new phone is not governed by it.
class AndroidBackupNotifier extends Notifier<bool> {
  bool _changedBeforeLoad = false;

  /// Completes once the stored choice has been read. Until then the state is off.
  late Future<void> ready;

  @override
  bool build() {
    ready = _load();
    return false;
  }

  Future<void> _load() async {
    try {
      final stored = await ref.read(androidBackupStoreProvider).load();
      if (stored != null && !_changedBeforeLoad) state = stored;
    } catch (e) {
      ref.read(appLoggerProvider).warning('[Backup] Could not load the Google backup choice; using off: $e');
    }
  }

  void set(bool enabled) {
    _changedBeforeLoad = true;
    state = enabled;
    unawaited(_save(enabled));
  }

  Future<void> _save(bool enabled) async {
    try {
      await ref.read(androidBackupStoreProvider).save(enabled);
    } catch (e) {
      ref.read(appLoggerProvider).warning('[Backup] Could not save the Google backup choice: $e');
    }
  }
}

final androidBackupEnabledProvider = NotifierProvider<AndroidBackupNotifier, bool>(AndroidBackupNotifier.new);

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eudaemonia/features/settings/android_backup_settings.dart';

class _InMemoryBackupStore implements AndroidBackupStore {
  bool? stored;
  int saves = 0;
  _InMemoryBackupStore([this.stored]);

  @override
  Future<bool?> load() async => stored;

  @override
  Future<void> save(bool enabled) async {
    saves++;
    stored = enabled;
  }
}

class _FailingBackupStore implements AndroidBackupStore {
  @override
  Future<bool?> load() async => throw StateError('disk gone');

  @override
  Future<void> save(bool enabled) async => throw StateError('disk gone');
}

void main() {
  group('Android backup setting', () {
    test('is off until something is stored, loads a stored choice and stores a change', () async {
      final empty = ProviderContainer(overrides: [
        androidBackupStoreProvider.overrideWithValue(_InMemoryBackupStore()),
      ]);
      addTearDown(empty.dispose);
      expect(empty.read(androidBackupEnabledProvider), isFalse, reason: 'off before the store answers');
      await empty.read(androidBackupEnabledProvider.notifier).ready;
      expect(empty.read(androidBackupEnabledProvider), isFalse);

      final stored = _InMemoryBackupStore(true);
      final container = ProviderContainer(overrides: [androidBackupStoreProvider.overrideWithValue(stored)]);
      addTearDown(container.dispose);
      await container.read(androidBackupEnabledProvider.notifier).ready;
      expect(container.read(androidBackupEnabledProvider), isTrue);

      container.read(androidBackupEnabledProvider.notifier).set(false);
      expect(container.read(androidBackupEnabledProvider), isFalse, reason: 'synchronous');
      await Future<void>.delayed(Duration.zero);
      expect(stored.stored, isFalse);
      expect(stored.saves, 1);
    });

    test('a choice made before the stored one has loaded is not overwritten by it', () async {
      final stored = _InMemoryBackupStore(false);
      final container = ProviderContainer(overrides: [androidBackupStoreProvider.overrideWithValue(stored)]);
      addTearDown(container.dispose);
      final notifier = container.read(androidBackupEnabledProvider.notifier);
      notifier.set(true);
      await notifier.ready;
      expect(container.read(androidBackupEnabledProvider), isTrue);
    });

    test('a store that fails never throws: the switch stays off and a change still shows', () async {
      final container = ProviderContainer(overrides: [androidBackupStoreProvider.overrideWithValue(_FailingBackupStore())]);
      addTearDown(container.dispose);
      final notifier = container.read(androidBackupEnabledProvider.notifier);
      await notifier.ready;
      expect(container.read(androidBackupEnabledProvider), isFalse);
      notifier.set(true);
      await Future<void>.delayed(Duration.zero);
      expect(container.read(androidBackupEnabledProvider), isTrue);
    });
  });

  group('SharedPreferencesAndroidBackupStore', () {
    test('uses the documented key, which the native backup agent reads as flutter.<key>', () {
      expect(SharedPreferencesAndroidBackupStore.key, 'backup.androidBackupEnabled');
      final kotlin = File('android/app/src/main/kotlin/org/hashilabs/eudaemonia/BackupPolicy.kt').readAsStringSync();
      expect(kotlin, contains('"flutter.${SharedPreferencesAndroidBackupStore.key}"'));
    });

    test('the model-setup mark the backup agent removes after a restore is the key the app stores', () {
      final dart = File('lib/features/models/application/model_settings.dart').readAsStringSync();
      expect(dart, contains("'models.setupShown'"));
      final kotlin = File('android/app/src/main/kotlin/org/hashilabs/eudaemonia/BackupPolicy.kt').readAsStringSync();
      expect(kotlin, contains('"flutter.models.setupShown"'));
    });

    test('a Google backup is made only when Android can encrypt it end to end', () {
      final rules = File('android/app/src/main/res/xml/data_extraction_rules.xml').readAsStringSync();
      expect(rules, contains('<cloud-backup disableIfNoEncryptionCapabilities="true">'));
    });

    test('stores a bool under that key and reads it back; nothing stored reads as null', () async {
      SharedPreferences.setMockInitialValues({});
      final store = SharedPreferencesAndroidBackupStore();
      expect(await store.load(), isNull);
      await store.save(true);
      expect((await SharedPreferences.getInstance()).getBool('backup.androidBackupEnabled'), isTrue);
      expect(await store.load(), isTrue);
      await store.save(false);
      expect(await store.load(), isFalse);
    });
  });
}

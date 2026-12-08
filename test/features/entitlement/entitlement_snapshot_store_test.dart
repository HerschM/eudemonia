import 'package:eudaemonia/features/entitlement/data/entitlement_snapshot_store.dart';
import 'package:eudaemonia/features/entitlement/domain/entitlement.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final confirmed = DateTime.utc(2027, 4, 5, 6, 7, 8, 9);

  Future<void> roundTrip(EntitlementSnapshotStore store) async {
    expect(await store.read(), isNull);

    await store.write(EntitlementSnapshot(tier: EntitlementTier.subscribed, confirmedAt: confirmed));
    expect(await store.read(), EntitlementSnapshot(tier: EntitlementTier.subscribed, confirmedAt: confirmed));

    await store.write(EntitlementSnapshot(tier: EntitlementTier.lifetime, confirmedAt: confirmed.add(const Duration(days: 1))));
    expect((await store.read())!.tier, EntitlementTier.lifetime);

    await store.clear();
    expect(await store.read(), isNull);
  }

  test('the in-memory store round-trips, replaces and clears', () => roundTrip(InMemoryEntitlementSnapshotStore()));

  group('SharedPreferences store', () {
    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
    });

    test('round-trips, replaces and clears', () => roundTrip(SharedPreferencesEntitlementSnapshotStore()));

    test('reads the snapshot back in UTC to the millisecond', () async {
      final store = SharedPreferencesEntitlementSnapshotStore();
      await store.write(EntitlementSnapshot(tier: EntitlementTier.lifetime, confirmedAt: confirmed));
      final back = (await store.read())!;
      expect(back.confirmedAt, confirmed);
      expect(back.confirmedAt.isUtc, isTrue);
    });

    test('a second instance sees what the first wrote', () async {
      await SharedPreferencesEntitlementSnapshotStore()
          .write(EntitlementSnapshot(tier: EntitlementTier.subscribed, confirmedAt: confirmed));
      expect((await SharedPreferencesEntitlementSnapshotStore().read())!.tier, EntitlementTier.subscribed);
    });

    final corrupt = <String, String>{
      'not JSON': 'garbage',
      'JSON of the wrong shape': '[1,2]',
      'a missing time': '{"tier":"lifetime"}',
      'an unknown tier': '{"tier":"platinum","confirmedAtMs":1}',
      'a tier that is never stored (free)': '{"tier":"free","confirmedAtMs":1}',
      'a tier that is never stored (earlyAccess)': '{"tier":"earlyAccess","confirmedAtMs":1}',
      'a time of the wrong type': '{"tier":"lifetime","confirmedAtMs":"soon"}',
    };
    for (final entry in corrupt.entries) {
      test('unreadable value is no snapshot: ${entry.key}', () async {
        SharedPreferences.setMockInitialValues({'entitlement.snapshot': entry.value});
        expect(await SharedPreferencesEntitlementSnapshotStore().read(), isNull);
      });
    }
  });

  test('writing a tier that is never stored is a programming error', () {
    final store = InMemoryEntitlementSnapshotStore();
    expect(
      () => store.write(EntitlementSnapshot(tier: EntitlementTier.free, confirmedAt: confirmed)),
      throwsArgumentError,
    );
    expect(
      () => store.write(EntitlementSnapshot(tier: EntitlementTier.earlyAccess, confirmedAt: confirmed)),
      throwsArgumentError,
    );
  });
}

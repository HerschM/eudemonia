import 'package:eudaemonia/features/synthesis/application/last_thought_time_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('nothing is stored before the first thought', () async {
    expect(await SharedPreferencesLastThoughtTimeStore().read(), isNull);
  });

  test('the time of the last thought survives a restart (a new store reads what the old one wrote)', () async {
    final at = DateTime.fromMillisecondsSinceEpoch(1796000000123);
    await SharedPreferencesLastThoughtTimeStore().write(at);

    expect(await SharedPreferencesLastThoughtTimeStore().read(), at);
    expect((await SharedPreferences.getInstance()).getInt('synthesis.lastThoughtSavedAt'), 1796000000123);
  });

  test('a later write replaces the earlier one', () async {
    final store = SharedPreferencesLastThoughtTimeStore();
    await store.write(DateTime.fromMillisecondsSinceEpoch(1000));
    await store.write(DateTime.fromMillisecondsSinceEpoch(2000));

    expect(await store.read(), DateTime.fromMillisecondsSinceEpoch(2000));
  });

  test('the in-memory store round-trips too', () async {
    final store = InMemoryLastThoughtTimeStore();
    expect(await store.read(), isNull);
    await store.write(DateTime(2026, 12, 12, 9));
    expect(await store.read(), DateTime(2026, 12, 12, 9));
  });
}

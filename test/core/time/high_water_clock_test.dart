import 'package:eudaemonia/core/time/high_water_clock.dart';
import 'package:eudaemonia/core/time/high_water_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A store that counts its writes and can be told to fail.
class _SpyStore implements HighWaterStore {
  DateTime? stored;
  int writes = 0;
  bool failReads = false;
  bool failWrites = false;

  @override
  Future<DateTime?> read() async {
    if (failReads) throw StateError('read failed');
    return stored;
  }

  @override
  Future<void> write(DateTime highest) async {
    if (failWrites) throw StateError('write failed');
    writes++;
    stored = highest;
  }
}

void main() {
  final t0 = DateTime.utc(2027, 1, 10, 12);
  late DateTime real;
  late _SpyStore store;

  Future<HighWaterClock> open({Duration granularity = Duration.zero}) =>
      HighWaterClock.open(clock: () => real, store: store, persistGranularity: granularity);

  setUp(() {
    real = t0;
    store = _SpyStore();
  });

  test('follows the real clock and remembers the highest time it has seen', () async {
    final clock = await open();
    expect(clock.now(), t0);
    real = t0.add(const Duration(hours: 1));
    expect(clock.now(), t0.add(const Duration(hours: 1)));
    await clock.flush();
    expect(store.stored, t0.add(const Duration(hours: 1)));
  });

  test('never goes backwards when the user sets the clock back', () async {
    final clock = await open();
    real = t0.add(const Duration(days: 3));
    expect(clock.now(), t0.add(const Duration(days: 3)));

    real = t0; // the user sets the date back three days
    expect(clock.now(), t0.add(const Duration(days: 3)));
    real = t0.add(const Duration(days: 2));
    expect(clock.now(), t0.add(const Duration(days: 3)));

    real = t0.add(const Duration(days: 3, minutes: 1)); // real time catches up
    expect(clock.now(), t0.add(const Duration(days: 3, minutes: 1)));
  });

  test('a clock set forward is followed at once', () async {
    final clock = await open();
    clock.now();
    real = t0.add(const Duration(days: 400));
    expect(clock.now(), t0.add(const Duration(days: 400)));
  });

  test('the highest time survives a restart, so a clock set back while the app was closed is ignored', () async {
    final first = await open();
    real = t0.add(const Duration(days: 5));
    first.now();
    await first.flush();

    real = t0; // set back before the next start
    final second = await open();
    expect(second.now(), t0.add(const Duration(days: 5)));
  });

  test('observe takes a reading from the caller and never returns less than the highest seen', () async {
    final clock = await open();
    expect(clock.observe(t0.add(const Duration(days: 1))), t0.add(const Duration(days: 1)));
    expect(clock.observe(t0.subtract(const Duration(days: 9))), t0.add(const Duration(days: 1)));
    // The injected clock still counts: a reading behind it is lifted to it.
    real = t0.add(const Duration(days: 2));
    expect(clock.observe(t0), t0.add(const Duration(days: 2)));
  });

  test('every answer is in UTC, whatever zone the readings come in', () async {
    real = DateTime(2027, 3, 4, 5);
    final clock = await open();
    expect(clock.now().isUtc, isTrue);
    expect(clock.observe(DateTime(2027, 3, 4, 6)).isUtc, isTrue);
  });

  test('writes only when the highest time advances by the persist granularity', () async {
    final clock = await open(granularity: const Duration(minutes: 1));
    clock.now();
    await clock.flush();
    expect(store.writes, 1);

    real = t0.add(const Duration(seconds: 30));
    clock.now();
    await clock.flush();
    expect(store.writes, 1, reason: 'under the granularity nothing is written');

    real = t0.add(const Duration(minutes: 1));
    clock.now();
    await clock.flush();
    expect(store.writes, 2);
    expect(store.stored, t0.add(const Duration(minutes: 1)));
  });

  test('with no granularity every advance is written, a repeated reading is not', () async {
    final clock = await open();
    clock.now();
    clock.now();
    await clock.flush();
    expect(store.writes, 1);
    real = t0.add(const Duration(milliseconds: 1));
    clock.now();
    await clock.flush();
    expect(store.writes, 2);
  });

  test('a store that cannot be read starts with no history, one that cannot be written does not stop the clock', () async {
    store.failReads = true;
    store.failWrites = true;
    final clock = await open();
    expect(clock.now(), t0);
    real = t0.add(const Duration(hours: 2));
    expect(clock.now(), t0.add(const Duration(hours: 2)));
    real = t0;
    expect(clock.now(), t0.add(const Duration(hours: 2)), reason: 'the in-memory high-water mark still holds');
    await clock.flush();
  });

  group('stores', () {
    test('the in-memory store round-trips', () async {
      final memory = InMemoryHighWaterStore();
      expect(await memory.read(), isNull);
      await memory.write(t0);
      expect(await memory.read(), t0);
    });

    test('the SharedPreferences store round-trips to the millisecond and reads back in UTC', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
      final prefs = SharedPreferencesHighWaterStore();
      expect(await prefs.read(), isNull);

      final moment = DateTime.utc(2027, 5, 6, 7, 8, 9, 123);
      await prefs.write(moment);
      final back = await prefs.read();
      expect(back, moment);
      expect(back!.isUtc, isTrue);
    });
  });
}

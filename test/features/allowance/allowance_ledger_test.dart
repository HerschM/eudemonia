import 'package:eudaemonia/features/allowance/data/allowance_ledger_store.dart';
import 'package:eudaemonia/features/allowance/domain/allowance_ledger.dart';
import 'package:eudaemonia/features/allowance/domain/allowance_policy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final t0 = DateTime.utc(2027, 2, 1, 8);
  const window = AllowancePolicy.window;
  const trial = AllowancePolicy.trial;
  const oneMs = Duration(milliseconds: 1);

  test('the policy constants are the decided defaults (a change here is a deliberate decision)', () {
    expect(AllowancePolicy.trialDays, 14);
    expect(AllowancePolicy.trial, const Duration(days: 14));
    expect(AllowancePolicy.windowDays, 7);
    expect(AllowancePolicy.window, const Duration(days: 7));
    expect(AllowancePolicy.passesPerWindow, 1);
  });

  group('trial', () {
    final started = AllowanceLedger.empty.beginTrial(t0);

    test('first use is recorded once and never moves', () {
      expect(started.firstUseAt, t0);
      expect(started.beginTrial(t0.add(const Duration(days: 3))).firstUseAt, t0);
    });

    test('a ledger that has not begun is in its trial, because the trial starts at first use', () {
      expect(AllowanceLedger.empty.inTrial(t0), isTrue);
    });

    final rows = <({String name, Duration since, bool inTrial})>[
      (name: 'at first use', since: Duration.zero, inTrial: true),
      (name: 'one day in', since: const Duration(days: 1), inTrial: true),
      (name: 'a millisecond before the end', since: trial - oneMs, inTrial: true),
      (name: 'exactly at the end (the trial is over)', since: trial, inTrial: false),
      (name: 'a millisecond past the end', since: trial + oneMs, inTrial: false),
      (name: 'a year later', since: const Duration(days: 365), inTrial: false),
      (name: 'before first use (clock oddity)', since: const Duration(days: -1), inTrial: true),
    ];
    for (final row in rows) {
      test(row.name, () => expect(started.inTrial(t0.add(row.since)), row.inTrial));
    }
  });

  group('free Synthesis', () {
    test('is available when none was ever started, with no next time', () {
      expect(AllowanceLedger.empty.passAvailable(t0), isTrue);
      expect(AllowanceLedger.empty.nextPassAt, isNull);
      expect(AllowanceLedger.empty.passInProgress(t0), isFalse);
    });

    final started = AllowanceLedger.empty.startPass(t0);

    test('startPass records the start and covers up to that moment', () {
      expect(started.lastPassStartedAt, t0);
      expect(started.coveredUntil, t0);
      expect(started.nextPassAt, t0.add(window));
    });

    final rows = <({String name, Duration since, bool available, bool inProgress})>[
      (name: 'at the start', since: Duration.zero, available: false, inProgress: true),
      (name: 'six days later', since: const Duration(days: 6), available: false, inProgress: true),
      (name: 'a millisecond before seven days', since: window - oneMs, available: false, inProgress: true),
      (name: 'exactly seven days after it started', since: window, available: true, inProgress: false),
      (name: 'a millisecond after seven days', since: window + oneMs, available: true, inProgress: false),
      (name: 'a month later', since: const Duration(days: 30), available: true, inProgress: false),
    ];
    for (final row in rows) {
      test(row.name, () {
        final at = t0.add(row.since);
        expect(started.passAvailable(at), row.available);
        expect(started.passInProgress(at), row.inProgress);
      });
    }

    test('the next free Synthesis is seven days after the previous one STARTED, not after it finished', () {
      final second = started.startPass(t0.add(window + const Duration(hours: 5)));
      expect(second.lastPassStartedAt, t0.add(window + const Duration(hours: 5)));
      expect(second.nextPassAt, t0.add(window + const Duration(hours: 5)).add(window));
      expect(second.coveredUntil, second.lastPassStartedAt);
    });

    test('a clock oddity (now before the start) is not a fresh pass', () {
      expect(started.passAvailable(t0.subtract(const Duration(days: 1))), isFalse);
    });

    test('covered-until set without a start time is not a pass in progress', () {
      final odd = AllowanceLedger(coveredUntil: t0);
      expect(odd.passInProgress(t0), isFalse);
    });

    test('startPass keeps the first-use time', () {
      expect(AllowanceLedger.empty.beginTrial(t0).startPass(t0.add(trial)).firstUseAt, t0);
    });
  });

  group('covers', () {
    final ledger = AllowanceLedger.empty.startPass(t0);

    test('a thought captured up to and including the moment the pass started is covered', () {
      expect(ledger.covers(t0.subtract(const Duration(days: 40))), isTrue);
      expect(ledger.covers(t0.subtract(oneMs)), isTrue);
      expect(ledger.covers(t0), isTrue);
    });

    test('a thought captured after it is not', () {
      expect(ledger.covers(t0.add(oneMs)), isFalse);
    });

    test('nothing is covered before a pass was ever started', () {
      expect(AllowanceLedger.empty.covers(t0.subtract(const Duration(days: 1))), isFalse);
    });

    test('a later pass moves the line forward', () {
      final later = ledger.startPass(t0.add(window));
      expect(later.covers(t0.add(const Duration(days: 3))), isTrue);
      expect(later.covers(t0.add(window).add(oneMs)), isFalse);
    });
  });

  test('times are held in UTC whatever zone they come in', () {
    final local = DateTime(2027, 2, 1, 8);
    final ledger = AllowanceLedger.empty.beginTrial(local).startPass(local);
    expect(ledger.firstUseAt!.isUtc, isTrue);
    expect(ledger.lastPassStartedAt!.isUtc, isTrue);
    expect(ledger.coveredUntil!.isUtc, isTrue);
  });

  group('stores', () {
    final full = AllowanceLedger(
      firstUseAt: DateTime.utc(2027, 1, 1, 1, 1, 1, 1),
      lastPassStartedAt: DateTime.utc(2027, 2, 2, 2, 2, 2, 2),
      coveredUntil: DateTime.utc(2027, 2, 2, 2, 2, 2, 2),
    );

    Future<void> roundTrip(AllowanceLedgerStore store) async {
      expect(await store.read(), AllowanceLedger.empty);
      await store.write(full);
      expect(await store.read(), full);
      final firstUseOnly = AllowanceLedger.empty.beginTrial(t0);
      await store.write(firstUseOnly);
      expect(await store.read(), firstUseOnly);
    }

    test('in-memory round trip', () => roundTrip(InMemoryAllowanceLedgerStore()));

    group('SharedPreferences', () {
      setUp(() {
        TestWidgetsFlutterBinding.ensureInitialized();
        SharedPreferences.setMockInitialValues({});
      });

      test('round trip, with absent fields staying absent', () => roundTrip(SharedPreferencesAllowanceLedgerStore()));

      test('a second instance sees what the first wrote, in UTC', () async {
        await SharedPreferencesAllowanceLedgerStore().write(full);
        final back = await SharedPreferencesAllowanceLedgerStore().read();
        expect(back.firstUseAt!.isUtc, isTrue);
        expect(back, full);
      });

      final corrupt = <String, String>{
        'not JSON': 'garbage',
        'JSON of the wrong shape': '"x"',
        'a time of the wrong type': '{"firstUseMs":"yesterday"}',
      };
      for (final entry in corrupt.entries) {
        test('an unreadable value is an empty ledger: ${entry.key}', () async {
          SharedPreferences.setMockInitialValues({'allowance.ledger': entry.value});
          expect(await SharedPreferencesAllowanceLedgerStore().read(), AllowanceLedger.empty);
        });
      }
    });
  });
}

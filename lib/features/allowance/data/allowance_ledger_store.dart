import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/allowance_ledger.dart';

/// Keeps the allowance ledger between runs. A ledger that was never written, or cannot be read, is
/// the empty one.
abstract class AllowanceLedgerStore {
  Future<AllowanceLedger> read();
  Future<void> write(AllowanceLedger ledger);
}

class InMemoryAllowanceLedgerStore implements AllowanceLedgerStore {
  AllowanceLedger _ledger;

  InMemoryAllowanceLedgerStore({AllowanceLedger? ledger}) : _ledger = ledger ?? AllowanceLedger.empty;

  @override
  Future<AllowanceLedger> read() async => _ledger;

  @override
  Future<void> write(AllowanceLedger ledger) async => _ledger = ledger;
}

/// One JSON value under one key, so the three times can never be torn apart.
class SharedPreferencesAllowanceLedgerStore implements AllowanceLedgerStore {
  static const _key = 'allowance.ledger';

  @override
  Future<AllowanceLedger> read() async {
    final raw = (await SharedPreferences.getInstance()).getString(_key);
    if (raw == null) return AllowanceLedger.empty;
    try {
      final json = jsonDecode(raw);
      if (json is! Map<String, dynamic>) return AllowanceLedger.empty;
      return AllowanceLedger(
        firstUseAt: _time(json['firstUseMs']),
        lastPassStartedAt: _time(json['lastPassStartedMs']),
        coveredUntil: _time(json['coveredUntilMs']),
      );
    } on FormatException {
      return AllowanceLedger.empty;
    }
  }

  @override
  Future<void> write(AllowanceLedger ledger) async {
    await (await SharedPreferences.getInstance()).setString(
      _key,
      jsonEncode({
        'firstUseMs': ledger.firstUseAt?.millisecondsSinceEpoch,
        'lastPassStartedMs': ledger.lastPassStartedAt?.millisecondsSinceEpoch,
        'coveredUntilMs': ledger.coveredUntil?.millisecondsSinceEpoch,
      }),
    );
  }

  /// A time of the wrong type makes the whole value unreadable.
  static DateTime? _time(Object? ms) {
    if (ms == null) return null;
    if (ms is! int) throw const FormatException('not a time');
    return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  }
}

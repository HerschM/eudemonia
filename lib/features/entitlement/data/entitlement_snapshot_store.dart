import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/entitlement.dart';

/// Keeps the last confirmed paid tier between runs. Only [EntitlementTier.subscribed] and
/// [EntitlementTier.lifetime] can be stored; writing another tier throws [ArgumentError].
abstract class EntitlementSnapshotStore {
  Future<EntitlementSnapshot?> read();
  Future<void> write(EntitlementSnapshot snapshot);
  Future<void> clear();
}

bool _isStorable(EntitlementTier tier) => tier == EntitlementTier.subscribed || tier == EntitlementTier.lifetime;

void _requireStorable(EntitlementSnapshot snapshot) {
  if (!_isStorable(snapshot.tier)) {
    throw ArgumentError.value(snapshot.tier, 'snapshot.tier', 'only a paid tier is stored');
  }
}

class InMemoryEntitlementSnapshotStore implements EntitlementSnapshotStore {
  EntitlementSnapshot? _snapshot;

  @override
  Future<EntitlementSnapshot?> read() async => _snapshot;

  @override
  Future<void> write(EntitlementSnapshot snapshot) async {
    _requireStorable(snapshot);
    _snapshot = snapshot;
  }

  @override
  Future<void> clear() async => _snapshot = null;
}

/// One JSON value under one key, so the tier and the time can never be torn apart. A value that
/// cannot be read is no snapshot.
class SharedPreferencesEntitlementSnapshotStore implements EntitlementSnapshotStore {
  static const _key = 'entitlement.snapshot';

  @override
  Future<EntitlementSnapshot?> read() async {
    final raw = (await SharedPreferences.getInstance()).getString(_key);
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw);
      if (json is! Map<String, dynamic>) return null;
      final tier = EntitlementTier.values.asNameMap()[json['tier']];
      final ms = json['confirmedAtMs'];
      if (tier == null || !_isStorable(tier) || ms is! int) return null;
      return EntitlementSnapshot(tier: tier, confirmedAt: DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true));
    } on FormatException {
      return null;
    }
  }

  @override
  Future<void> write(EntitlementSnapshot snapshot) async {
    _requireStorable(snapshot);
    await (await SharedPreferences.getInstance()).setString(
      _key,
      jsonEncode({'tier': snapshot.tier.name, 'confirmedAtMs': snapshot.confirmedAt.millisecondsSinceEpoch}),
    );
  }

  @override
  Future<void> clear() async => (await SharedPreferences.getInstance()).remove(_key);
}

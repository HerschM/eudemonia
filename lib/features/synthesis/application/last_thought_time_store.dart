import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// When the last thought reached Capture. Automatic synthesis measures its quiet period from this
/// stored time (Round 8, decision 1), so a restart, or a phone that slept through the period,
/// never gives the waiting thoughts a fresh full period.
abstract class LastThoughtTimeStore {
  /// Null when nothing was stored (a fresh install, or thoughts left by an older version).
  Future<DateTime?> read();

  Future<void> write(DateTime time);
}

class SharedPreferencesLastThoughtTimeStore implements LastThoughtTimeStore {
  static const _key = 'synthesis.lastThoughtSavedAt';

  @override
  Future<DateTime?> read() async {
    final millis = (await SharedPreferences.getInstance()).getInt(_key);
    return millis == null ? null : DateTime.fromMillisecondsSinceEpoch(millis);
  }

  @override
  Future<void> write(DateTime time) async {
    await (await SharedPreferences.getInstance()).setInt(_key, time.millisecondsSinceEpoch);
  }
}

class InMemoryLastThoughtTimeStore implements LastThoughtTimeStore {
  DateTime? _time;

  InMemoryLastThoughtTimeStore([this._time]);

  @override
  Future<DateTime?> read() async => _time;

  @override
  Future<void> write(DateTime time) async => _time = time;
}

final lastThoughtTimeStoreProvider =
    Provider<LastThoughtTimeStore>((ref) => SharedPreferencesLastThoughtTimeStore());

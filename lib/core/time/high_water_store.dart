import 'package:shared_preferences/shared_preferences.dart';

/// Where the highest time the app has ever seen is kept between runs.
abstract class HighWaterStore {
  Future<DateTime?> read();
  Future<void> write(DateTime highest);
}

class SharedPreferencesHighWaterStore implements HighWaterStore {
  static const _key = 'clock.highWaterMs';

  @override
  Future<DateTime?> read() async {
    final ms = (await SharedPreferences.getInstance()).getInt(_key);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  }

  @override
  Future<void> write(DateTime highest) async =>
      (await SharedPreferences.getInstance()).setInt(_key, highest.millisecondsSinceEpoch);
}

class InMemoryHighWaterStore implements HighWaterStore {
  DateTime? _highest;

  InMemoryHighWaterStore({DateTime? highest}) : _highest = highest?.toUtc();

  @override
  Future<DateTime?> read() async => _highest;

  @override
  Future<void> write(DateTime highest) async => _highest = highest.toUtc();
}

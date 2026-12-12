import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Durable storage for the notice log: one JSON text, written and read whole.
abstract class NoticeLogStore {
  Future<String?> load();
  Future<void> save(String json);
}

class SharedPreferencesNoticeLogStore implements NoticeLogStore {
  static const key = 'notices.log';

  @override
  Future<String?> load() async => (await SharedPreferences.getInstance()).getString(key);

  @override
  Future<void> save(String json) async => (await SharedPreferences.getInstance()).setString(key, json);
}

final noticeLogStoreProvider = Provider<NoticeLogStore>((ref) => SharedPreferencesNoticeLogStore());

import 'package:eudaemonia/features/notices/application/notice_log_store.dart';
import 'package:eudaemonia/features/notices/domain/app_notice.dart';

/// The notice log's storage in memory: what was saved, how often, and what reading or writing does
/// when the phone's storage fails.
class InMemoryNoticeLogStore implements NoticeLogStore {
  String? stored;
  int saves = 0;
  bool failLoad = false;
  bool failSave = false;

  InMemoryNoticeLogStore([this.stored]);

  @override
  Future<String?> load() async {
    if (failLoad) throw StateError('storage unreadable');
    return stored;
  }

  @override
  Future<void> save(String json) async {
    if (failSave) throw StateError('storage full');
    saves++;
    stored = json;
  }
}

AppNotice rewriteNotice(
  String clusterId, {
  String label = '#S-01',
  String styleId = 'journal',
  String styleLabel = 'Journal entry',
  RewriteFailureKind kind = RewriteFailureKind.styleChange,
  DateTime? time,
  bool seen = false,
}) =>
    AppNotice.rewriteFailed(
      clusterId: clusterId,
      label: label,
      styleId: styleId,
      styleLabel: styleLabel,
      rewrite: kind,
      time: time ?? DateTime(2026, 12, 12, 10),
      seen: seen,
    );

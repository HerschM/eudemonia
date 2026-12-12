import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/core/logger/app_logger.dart';
import 'package:eudaemonia/features/notices/application/notice_log_store.dart';
import 'package:eudaemonia/features/notices/domain/app_notice.dart';

/// How many stored messages are kept; the oldest is dropped beyond it.
const int noticeLogLimit = 20;

/// What the notice log keeps: the stored messages (a failed rewrite per note, one failed run),
/// oldest first, and what the user did to the messages the app derives from its state (dismissed
/// them, saw them), so that a dismissed message stays away until something new is wrong.
class NoticeLogState {
  final List<AppNotice> events;

  /// The thoughts that were failed when the user dismissed their message, and those that were
  /// failed when the user last opened the list.
  final Set<int> dismissedThoughts;
  final Set<int> seenThoughts;

  /// The same for the failed recordings, by how many there were.
  final int dismissedRecordings;
  final int seenRecordings;

  const NoticeLogState({
    this.events = const [],
    this.dismissedThoughts = const {},
    this.seenThoughts = const {},
    this.dismissedRecordings = 0,
    this.seenRecordings = 0,
  });

  static const NoticeLogState empty = NoticeLogState();

  NoticeLogState copyWith({
    List<AppNotice>? events,
    Set<int>? dismissedThoughts,
    Set<int>? seenThoughts,
    int? dismissedRecordings,
    int? seenRecordings,
  }) =>
      NoticeLogState(
        events: events ?? this.events,
        dismissedThoughts: dismissedThoughts ?? this.dismissedThoughts,
        seenThoughts: seenThoughts ?? this.seenThoughts,
        dismissedRecordings: dismissedRecordings ?? this.dismissedRecordings,
        seenRecordings: seenRecordings ?? this.seenRecordings,
      );

  /// The log as text, for the store.
  String encode() => jsonEncode({
        'events': [for (final e in events) _eventToJson(e)],
        'thoughts': {'dismissed': dismissedThoughts.toList()..sort(), 'seen': seenThoughts.toList()..sort()},
        'recordings': {'dismissed': dismissedRecordings, 'seen': seenRecordings},
      });

  /// The log from stored text. Anything unreadable gives an empty log, or leaves out the one
  /// message that cannot be read; it never throws.
  static NoticeLogState decode(String? text) {
    if (text == null || text.isEmpty) return empty;
    try {
      final json = jsonDecode(text);
      if (json is! Map) return empty;
      final events = <AppNotice>[];
      final stored = json['events'];
      if (stored is List) {
        for (final item in stored) {
          final event = _eventFromJson(item);
          if (event != null) events.add(event);
        }
      }
      final thoughts = json['thoughts'];
      final recordings = json['recordings'];
      return NoticeLogState(
        events: events.length > noticeLogLimit ? events.sublist(events.length - noticeLogLimit) : events,
        dismissedThoughts: thoughts is Map ? _ids(thoughts['dismissed']) : const {},
        seenThoughts: thoughts is Map ? _ids(thoughts['seen']) : const {},
        dismissedRecordings: recordings is Map ? _count(recordings['dismissed']) : 0,
        seenRecordings: recordings is Map ? _count(recordings['seen']) : 0,
      );
    } catch (_) {
      return empty;
    }
  }

  static Set<int> _ids(Object? value) => value is List ? {for (final id in value) if (id is int) id} : const {};

  static int _count(Object? value) => value is int && value > 0 ? value : 0;

  static Map<String, Object?> _eventToJson(AppNotice e) => {
        'kind': e.kind.name,
        'time': e.time?.millisecondsSinceEpoch,
        'seen': e.seen,
        if (e.kind == NoticeKind.rewriteFailed) ...{
          'clusterId': e.clusterId,
          'label': e.label,
          'styleId': e.styleId,
          'styleLabel': e.styleLabel,
          'rewrite': e.rewrite?.name,
        },
      };

  static AppNotice? _eventFromJson(Object? item) {
    if (item is! Map) return null;
    final time = item['time'];
    if (time is! int) return null;
    final at = DateTime.fromMillisecondsSinceEpoch(time);
    final seen = item['seen'] == true;
    switch (item['kind']) {
      case 'runFailed':
        return AppNotice.runFailed(time: at, seen: seen);
      case 'rewriteFailed':
        final clusterId = item['clusterId'];
        final label = item['label'];
        final styleId = item['styleId'];
        final styleLabel = item['styleLabel'];
        final rewrite = RewriteFailureKind.values.where((k) => k.name == item['rewrite']).firstOrNull;
        if (clusterId is! String || label is! String || styleId is! String || styleLabel is! String || rewrite == null) {
          return null;
        }
        return AppNotice.rewriteFailed(
          clusterId: clusterId,
          label: label,
          styleId: styleId,
          styleLabel: styleLabel,
          rewrite: rewrite,
          time: at,
          seen: seen,
        );
    }
    return null;
  }
}

/// The notice log: what the app remembers about its messages between launches. Stored in one JSON
/// text (`notices.log`). A failed rewrite and a failed run are added where they happen, also with no
/// screen showing; what the user dismisses or sees is kept so a message does not come back for
/// the same thing.
class NoticeLogNotifier extends Notifier<NoticeLogState> {
  bool _changedBeforeLoad = false;
  Future<void> _writes = Future.value();

  /// Completes once the stored log has been read (or could not be). Until then the state is empty
  /// plus what was added meanwhile.
  late Future<void> ready;

  /// Completes once every change made so far has been written (or could not be).
  Future<void> get written => _writes;

  @override
  NoticeLogState build() {
    ready = _load();
    return NoticeLogState.empty;
  }

  Future<void> _load() async {
    try {
      final text = await ref.read(noticeLogStoreProvider).load();
      if (!ref.mounted) return;
      final stored = NoticeLogState.decode(text);
      if (!_changedBeforeLoad) {
        state = stored;
        return;
      }
      // Something happened before the stored log arrived: keep both.
      final events = [
        for (final e in stored.events)
          if (!state.events.any((m) => m.id == e.id)) e,
        ...state.events,
      ];
      state = state.copyWith(
        events: events.length > noticeLogLimit ? events.sublist(events.length - noticeLogLimit) : events,
        dismissedThoughts: {...stored.dismissedThoughts, ...state.dismissedThoughts},
        seenThoughts: {...stored.seenThoughts, ...state.seenThoughts},
        dismissedRecordings: state.dismissedRecordings > stored.dismissedRecordings
            ? state.dismissedRecordings
            : stored.dismissedRecordings,
        seenRecordings: state.seenRecordings > stored.seenRecordings ? state.seenRecordings : stored.seenRecordings,
      );
      _persist();
    } catch (e) {
      if (ref.mounted) ref.read(appLoggerProvider).warning('[Notices] Could not read the stored messages: $e');
    }
  }

  /// Adds a stored message (a failed rewrite or a failed run). A newer one for the same note, or
  /// another failed run, replaces the older.
  void add(AppNotice event) {
    if (!event.isStored) throw ArgumentError.value(event, 'event', 'only a failed rewrite or run is stored');
    final events = [
      for (final e in state.events)
        if (e.id != event.id) e,
      event,
    ];
    _update(state.copyWith(
      events: events.length > noticeLogLimit ? events.sublist(events.length - noticeLogLimit) : events,
    ));
  }

  /// The user dismissed [notice]: a stored message goes; for the failed thoughts the ones failed
  /// now are remembered (instead of what was remembered before), for the failed recordings how many
  /// there are. Information is not dismissed.
  void dismiss(AppNotice notice) {
    switch (notice.kind) {
      case NoticeKind.rewriteFailed || NoticeKind.runFailed:
        _removeEvents((e) => e.id == notice.id);
      case NoticeKind.failedThoughts:
        _update(state.copyWith(dismissedThoughts: Set.of(notice.thoughtIds)));
      case NoticeKind.failedRecordings:
        if (notice.count > state.dismissedRecordings) _update(state.copyWith(dismissedRecordings: notice.count));
      case NoticeKind.unreadNotes:
        break;
    }
  }

  /// The user opened the list and saw [listed]: the stored messages among them are seen, and so are
  /// the thoughts and recordings that were failed (the thoughts of the message, not those seen before).
  void markSeen(Iterable<AppNotice> listed) {
    var events = state.events;
    var seenThoughts = state.seenThoughts;
    var seenRecordings = state.seenRecordings;
    for (final notice in listed) {
      switch (notice.kind) {
        case NoticeKind.rewriteFailed || NoticeKind.runFailed:
          events = [for (final e in events) e.id == notice.id ? e.markSeen() : e];
        case NoticeKind.failedThoughts:
          seenThoughts = Set.of(notice.thoughtIds);
        case NoticeKind.failedRecordings:
          if (notice.count > seenRecordings) seenRecordings = notice.count;
        case NoticeKind.unreadNotes:
          break;
      }
    }
    final changed = !_sameEvents(events, state.events) ||
        seenThoughts.length != state.seenThoughts.length ||
        !seenThoughts.containsAll(state.seenThoughts) ||
        seenRecordings != state.seenRecordings;
    if (changed) _update(state.copyWith(events: events, seenThoughts: seenThoughts, seenRecordings: seenRecordings));
  }

  /// The rewrite of the note [clusterId] was written (or the note is gone or edited by hand): its
  /// message is no longer true.
  void resolveRewrite(String clusterId) => _removeEvents((e) => e.id == rewriteFailedNoticeId(clusterId));

  /// A run completed, or found nothing to do: the message about a run that failed is no longer true.
  void resolveRun() => _removeEvents((e) => e.id == runFailedNoticeId);

  /// The thoughts failed now are [failedNow]: those no longer failed are forgotten, so that one
  /// failing again after a retry is news again.
  void forgetResolvedThoughts(Set<int> failedNow) {
    final dismissed = state.dismissedThoughts.intersection(failedNow);
    final seen = state.seenThoughts.intersection(failedNow);
    if (dismissed.length == state.dismissedThoughts.length && seen.length == state.seenThoughts.length) return;
    _update(state.copyWith(dismissedThoughts: dismissed, seenThoughts: seen));
  }

  /// [failedNow] recordings are failed: what was dismissed or seen beyond that is forgotten.
  void forgetResolvedRecordings(int failedNow) {
    final dismissed = state.dismissedRecordings > failedNow ? failedNow : state.dismissedRecordings;
    final seen = state.seenRecordings > failedNow ? failedNow : state.seenRecordings;
    if (dismissed == state.dismissedRecordings && seen == state.seenRecordings) return;
    _update(state.copyWith(dismissedRecordings: dismissed, seenRecordings: seen));
  }

  void _removeEvents(bool Function(AppNotice event) test) {
    if (!state.events.any(test)) return;
    _update(state.copyWith(events: [for (final e in state.events) if (!test(e)) e]));
  }

  bool _sameEvents(List<AppNotice> a, List<AppNotice> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _update(NoticeLogState next) {
    _changedBeforeLoad = true;
    state = next;
    _persist();
  }

  void _persist() {
    final json = state.encode();
    // After the stored log was read, so that what was stored is never overwritten unread.
    _writes = _writes.then((_) => ready).then((_) async {
      try {
        await ref.read(noticeLogStoreProvider).save(json);
      } catch (e) {
        if (ref.mounted) ref.read(appLoggerProvider).warning('[Notices] Could not store the messages: $e');
      }
    });
  }
}

final noticeLogProvider = NotifierProvider<NoticeLogNotifier, NoticeLogState>(NoticeLogNotifier.new);

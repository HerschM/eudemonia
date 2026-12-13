/// Daily session numbers: like Capture's `#NN`, a session is identified by its day and its
/// `#S-NN` number, and the counter restarts every calendar day. Pure Dart.
library;

import 'package:eudaemonia/core/formatting/thought_timestamp.dart';

import 'synthesis_cluster.dart';

/// `#S-NN` for [number], e.g. `#S-02`: the STORED form of a note's label. It is the identifier old
/// builds, backups and phone-to-phone copies also read, so its format never changes; what the user
/// reads is [noteLabel] of it.
String formatSessionLabel(int number) => '#S-${number.toString().padLeft(2, '0')}';

/// Numeric part of a `#S-NN` (stored) or `#N-NN` (read) label, or 0 when it cannot be parsed.
int sessionLabelNumber(String label) => int.tryParse(label.replaceFirst('#S-', '').replaceFirst('#N-', '')) ?? 0;

/// What the user reads for the stored label [stored]: `#S-07` reads `#N-07`. Anything that does not
/// start with `#S-` is returned unchanged, so it is idempotent on `#N-07`.
///
/// TASK-163 (the user, 2026-12-14): a note's label reads `#N-NN` wherever it is shown, copied or
/// shared. Only the reading changes: the stored `sequenceNumber` stays `#S-NN` (this task adds no migration
/// and no rewrite), so every screen shows a label through this function or
/// [SynthesisCluster.label], and logs, sorting and numbering keep the stored form.
String noteLabel(String stored) => stored.startsWith('#S-') ? '#N-${stored.substring(3)}' : stored;

DateTime calendarDayOf(DateTime time) => DateTime(time.year, time.month, time.day);

/// The number a new session starting at [start] gets: the highest number among [sessions] of
/// that day + 1. Gaps are allowed, as in Capture: a deleted session's number comes back only
/// when no higher number of that day exists.
int nextSessionNumber(Iterable<SynthesisCluster> sessions, DateTime start) {
  final day = calendarDayOf(start);
  var highest = 0;
  for (final s in sessions) {
    if (s.sessionDay != day) continue;
    final n = sessionLabelNumber(s.sequenceNumber);
    if (n > highest) highest = n;
  }
  return highest + 1;
}

/// Numbers [sessions] 1, 2, … per day in order of their start, keeping the list order. Used once
/// to move sessions numbered globally (before daily numbers) to daily numbers; idempotent.
List<SynthesisCluster> renumberSessionsByDay(List<SynthesisCluster> sessions) {
  final byDay = <DateTime, List<SynthesisCluster>>{};
  for (final s in sessions) {
    byDay.putIfAbsent(s.sessionDay, () => []).add(s);
  }
  final labels = <String, String>{};
  for (final day in byDay.values) {
    day.sort((a, b) {
      final byStart = a.sessionStart.compareTo(b.sessionStart);
      return byStart != 0
          ? byStart
          : sessionLabelNumber(a.sequenceNumber).compareTo(sessionLabelNumber(b.sequenceNumber));
    });
    for (var i = 0; i < day.length; i++) {
      labels[day[i].clusterId] = formatSessionLabel(i + 1);
    }
  }
  return [
    for (final s in sessions)
      labels[s.clusterId] == s.sequenceNumber ? s : s.copyWith(sequenceNumber: labels[s.clusterId]),
  ];
}

/// How a thought refers to the session that consumed it, as the user reads it: `#N-02` when the
/// session is from the day of [relativeTo] (the thought's capture time), else `#N-02 · 23/11`.
String sessionReferenceLabel(SynthesisCluster session, {required DateTime relativeTo}) =>
    session.sessionDay == calendarDayOf(relativeTo)
        ? session.label
        : '${session.label} · ${formatDayMonth(session.sessionDay)}';

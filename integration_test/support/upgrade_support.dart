/// What the upgrade check's tests of the NEW build share (TASK-148): reading `upgrade_manifest.json`, the
/// JSON shape of a thought and of a note (the same keys the OLD seed test writes), a report that collects
/// every check instead of stopping at the first, and the `chmod` that lets `adb pull` read what the app
/// wrote. See `integration_test/UPGRADE_CHECK.md`.
library;

import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:eudaemonia/features/notes/data/note_model.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_cluster.dart';
import 'package:ffi/ffi.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef Json = Map<String, Object?>;

const String upgradeManifestName = 'upgrade_manifest.json';
const String upgradeReportName = 'upgrade_report.json';

/// The manifest as the OLD seed test wrote it. Throws a [FormatException] when it is not a JSON object.
Json readManifest(File file) {
  final decoded = jsonDecode(file.readAsStringSync());
  if (decoded is! Map) throw FormatException('${file.path} is not a JSON object.');
  return decoded.cast<String, Object?>();
}

Json asJson(Object? value) => (value as Map).cast<String, Object?>();

List<Json> asJsonList(Object? value) => [for (final e in (value as List)) asJson(e)];

/// A thought as the manifest holds it (the keys of the OLD seed test's `_thoughtJson`, without `label`).
Json thoughtJson(Note n) => {
      'id': n.id,
      'rawText': n.rawText,
      'correctedText': n.correctedText,
      'state': n.state.name,
      'isRead': n.isRead,
      'isWritten': n.isWritten,
      'createdAtUs': n.createdAt?.microsecondsSinceEpoch,
      'createdAt': n.createdAt?.toIso8601String(),
      'dailySequenceNumber': n.dailySequenceNumber,
      'failureReason': n.failureReason,
      'synthesisAttempts': n.synthesisAttempts,
      'originalAudioPath': n.originalAudioPath,
    };

/// A note as the manifest holds it (the keys of the OLD seed test's `_sessionJson`).
Json sessionJson(SynthesisCluster c) => {
      'clusterId': c.clusterId,
      'sequenceNumber': c.sequenceNumber,
      'folder': c.folder,
      'appliedStyleId': c.appliedStyleId,
      'isHandEdited': c.isHandEdited,
      'synthesizedContent': c.synthesizedContent,
      'sessionStartUs': c.sessionStart.microsecondsSinceEpoch,
      'sessionEndUs': c.sessionEnd.microsecondsSinceEpoch,
      'sessionStart': c.sessionStart.toIso8601String(),
      'sessionDurationSeconds': c.sessionDuration.inSeconds,
      'thoughtIds': [for (final o in c.originNotes) o.id],
      'origins': [
        for (final o in c.originNotes)
          {
            'id': o.id,
            'formattedSequence': o.formattedSequence,
            'cleanedText': o.cleanedText,
            'timestampUs': o.timestamp.microsecondsSinceEpoch,
            'audioPath': o.audioPath,
          },
      ],
      'isUnread': c.isUnread,
      'isReprocessing': c.isReprocessing,
      'isActionExtracted': c.isActionExtracted,
    };

/// Every key of the app's own `SharedPreferences` with its type and value, sorted by key (the shape of
/// the manifest's `settings`).
Future<Json> dumpPreferences() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final keys = prefs.getKeys().toList()..sort();
  return {
    for (final key in keys) key: _typed(prefs.get(key)),
  };
}

Json _typed(Object? value) => {
      'type': switch (value) {
        bool() => 'bool',
        int() => 'int',
        double() => 'double',
        String() => 'string',
        List() => 'stringList',
        _ => 'unknown',
      },
      'value': value,
    };

/// [value] with every map's keys sorted, so that two equal documents encode to the same text.
Object? _canonical(Object? value) => switch (value) {
      Map() => {
          for (final k in (value.keys.map((k) => '$k').toList()..sort())) k: _canonical(value[k]),
        },
      List() => [for (final e in value) _canonical(e)],
      _ => value,
    };

/// Whether two JSON-like values are the same document (maps compared by content, in any key order).
bool sameJson(Object? a, Object? b) => jsonEncode(_canonical(a)) == jsonEncode(_canonical(b));

/// [value] for a message, cut at [limit] characters (a long note keeps its start and its end).
String show(Object? value, {int limit = 900}) {
  final text = value is String ? jsonEncode(value) : jsonEncode(_canonical(value));
  if (text.length <= limit) return text;
  final half = (limit - 20) ~/ 2;
  return '${text.substring(0, half)} ... [${text.length - 2 * half} characters left out] ... ${text.substring(text.length - half)}';
}

/// The fields in which [expected] and [actual] differ, one line each with both values; empty when equal.
List<String> differences(Json expected, Json actual, {Iterable<String>? keys}) {
  final names = keys ?? {...expected.keys, ...actual.keys};
  return [
    for (final key in names)
      if (!sameJson(expected[key], actual[key])) '$key: expected ${show(expected[key])}, found ${show(actual[key])}',
  ];
}

final int Function(Pointer<Utf8>, int) _chmod = DynamicLibrary.process()
    .lookupFunction<Int32 Function(Pointer<Utf8>, Uint32), int Function(Pointer<Utf8>, int)>('chmod');

/// Opens [file] (written by the app's own user) to every user so that `adb pull` can read it.
void openToAdb(File file) {
  final path = file.path.toNativeUtf8();
  try {
    _chmod(path, 0x1b6); // 0666
  } finally {
    malloc.free(path);
  }
}

/// Waits until [condition] holds or [timeout] passes; true when it held.
Future<bool> waitFor(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 30),
  Duration step = const Duration(milliseconds: 250),
}) async {
  final watch = Stopwatch()..start();
  while (!condition()) {
    if (watch.elapsed > timeout) return false;
    await Future<void>.delayed(step);
  }
  return true;
}

/// Same, for a condition that has to be read asynchronously.
Future<bool> waitForAsync(
  Future<bool> Function() condition, {
  Duration timeout = const Duration(seconds: 30),
  Duration step = const Duration(milliseconds: 250),
}) async {
  final watch = Stopwatch()..start();
  while (!await condition()) {
    if (watch.elapsed > timeout) return false;
    await Future<void>.delayed(step);
  }
  return true;
}

enum CheckStatus { passed, failed, skipped, info }

/// One check: what was expected, what was found and, for a difference the new build makes on purpose, the
/// migration that makes it.
class UpgradeCheck {
  final String group;
  final String id;
  final CheckStatus status;
  final String? expected;
  final String? actual;
  final String? reason;

  const UpgradeCheck(this.group, this.id, this.status, {this.expected, this.actual, this.reason});

  Json toJson() => {
        'group': group,
        'id': id,
        'status': status.name,
        if (expected != null) 'expected': expected,
        if (actual != null) 'actual': actual,
        if (reason != null) 'reason': reason,
      };
}

/// Collects every check so that one run shows every mismatch; [failures] decides the test at its end.
class UpgradeReport {
  final List<UpgradeCheck> checks = [];
  final Json facts = {};
  final Json durations = {};

  void _add(UpgradeCheck check) {
    checks.add(check);
    // ignore: avoid_print
    print('UPGRADE_VERIFY|${check.status.name}|${check.group}|${check.id}'
        '${check.status == CheckStatus.failed ? '|expected ${check.expected}|found ${check.actual}|${check.reason ?? ''}' : ''}');
  }

  /// Passes when [expected] and [actual] are the same value; otherwise fails with both. [reason] names the
  /// migration or rule that makes the expectation (shown on a pass and on a failure).
  void expectEqual(String group, String id, Object? expected, Object? actual, {String? reason}) {
    final same = sameJson(expected, actual);
    _add(UpgradeCheck(group, id, same ? CheckStatus.passed : CheckStatus.failed,
        expected: same ? null : show(expected), actual: same ? null : show(actual), reason: reason));
  }

  /// Passes when [condition] holds; otherwise fails with [detail].
  void expectTrue(String group, String id, bool condition, {String detail = '', String? reason}) {
    _add(UpgradeCheck(group, id, condition ? CheckStatus.passed : CheckStatus.failed,
        expected: condition ? null : 'true', actual: condition ? null : detail, reason: reason));
  }

  /// A check that cannot pass: [expected] and [actual] say what was looked for and what was there.
  void fail(String group, String id, {String? expected, String? actual, String? reason}) =>
      _add(UpgradeCheck(group, id, CheckStatus.failed, expected: expected, actual: actual, reason: reason));

  /// Something that could not be checked, and why (counts as neither a pass nor a failure).
  void skip(String group, String id, String reason) => _add(UpgradeCheck(group, id, CheckStatus.skipped, reason: reason));

  /// A fact worth reading in the report (not a pass or a failure).
  void info(String group, String id, String text) => _add(UpgradeCheck(group, id, CheckStatus.info, reason: text));

  List<UpgradeCheck> get failures => [for (final c in checks) if (c.status == CheckStatus.failed) c];

  int count(CheckStatus status) => checks.where((c) => c.status == status).length;

  String summary() {
    final lines = [
      '${count(CheckStatus.passed)} passed, ${count(CheckStatus.failed)} failed, ${count(CheckStatus.skipped)} skipped.',
      for (final c in failures)
        '- ${c.group} / ${c.id}: expected ${c.expected}, found ${c.actual}${c.reason == null ? '' : ' (${c.reason})'}',
    ];
    return lines.join('\n');
  }

  Json toJson(Json counts) => {
        'schema': 1,
        'counts': {
          ...counts,
          'checks': checks.length,
          'passed': count(CheckStatus.passed),
          'failed': count(CheckStatus.failed),
          'skipped': count(CheckStatus.skipped),
          'info': count(CheckStatus.info),
        },
        'durationsSeconds': durations,
        'facts': facts,
        'checks': [for (final c in checks) c.toJson()],
      };

  void write(File file, Json counts) {
    file.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(toJson(counts)), flush: true);
    openToAdb(file);
  }
}

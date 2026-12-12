/// What this phone has learned about how long its own Synthesis runs take (Round 8, decision 12:
/// "a rough range learned from the phone's own earlier runs", "stays true to the actual numbers
/// for the user").
///
/// Why nothing here is built in: the time a run takes depends on the phone, the model, whether the
/// app is in the foreground (in the background the engine runs on 2 threads and is about half as
/// fast), the first run after an install and the length of the thoughts; on the user's phone runs
/// took 54 s to 432 s. A constant of speed would be right for no phone, so the numbers the app
/// shows come from this phone's own completed runs only, measured by [SynthesisRunRecord]s and
/// turned into a typical time, and with enough runs a range, by [estimateRun]; with too few runs
/// of the model in use the estimate is null and the app says nothing rather than guess.
library;

import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One completed Synthesis run that wrote or rewrote at least one note, as the phone measured it.
class SynthesisRunRecord {
  /// `SynthesisModelProfile.modelFileName` of the model that wrote the notes.
  final String modelFile;

  /// The words the run's write turns read: the sum over the turns that ran, those rewritten and
  /// those attempted and rejected too, because they cost time (see `SynthesisProgress.words`).
  final int words;

  /// The number of thoughts the run set out to write: those waiting in Capture and those of the
  /// notes flagged for rewrite when it started.
  final int thoughts;

  /// The notes the run wrote or rewrote.
  final int notes;

  /// Wall time from taking the language model slot to the end of the run.
  final int seconds;

  /// Whether the app was in the foreground when the run started.
  final bool foreground;

  /// When the run ended.
  final DateTime at;

  const SynthesisRunRecord({
    required this.modelFile,
    required this.words,
    required this.thoughts,
    required this.notes,
    required this.seconds,
    required this.foreground,
    required this.at,
  });

  Map<String, Object?> toJson() => {
        'modelFile': modelFile,
        'words': words,
        'thoughts': thoughts,
        'notes': notes,
        'seconds': seconds,
        'foreground': foreground,
        'at': at.millisecondsSinceEpoch,
      };

  /// Fields it does not know are ignored; a field that is missing or of another type throws a
  /// [FormatException].
  factory SynthesisRunRecord.fromJson(Map<String, Object?> json) {
    int count(String name) {
      final value = json[name];
      if (value is int && value >= 0) return value;
      throw FormatException('"$name" is not a count: $value');
    }

    final modelFile = json['modelFile'];
    if (modelFile is! String || modelFile.isEmpty) throw FormatException('"modelFile" is not a name: $modelFile');
    final foreground = json['foreground'];
    if (foreground is! bool) throw FormatException('"foreground" is not a flag: $foreground');
    final at = json['at'];
    if (at is! int) throw FormatException('"at" is not a time: $at');
    return SynthesisRunRecord(
      modelFile: modelFile,
      words: count('words'),
      thoughts: count('thoughts'),
      notes: count('notes'),
      seconds: count('seconds'),
      foreground: foreground,
      at: DateTime.fromMillisecondsSinceEpoch(at),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SynthesisRunRecord &&
      other.modelFile == modelFile &&
      other.words == words &&
      other.thoughts == thoughts &&
      other.notes == notes &&
      other.seconds == seconds &&
      other.foreground == foreground &&
      other.at == at;

  @override
  int get hashCode => Object.hash(modelFile, words, thoughts, notes, seconds, foreground, at);

  @override
  String toString() => 'SynthesisRunRecord($modelFile, $words words, $thoughts thoughts, $notes notes, '
      '${seconds}s, ${foreground ? 'foreground' : 'background'}, $at)';
}

/// How many runs the history keeps: the newest, so it follows the phone as it changes (a new model,
/// an update, a fuller phone) instead of averaging over its whole life.
const int maxSynthesisRunRecords = 30;

/// The records of this phone's runs, oldest first, at most [maxSynthesisRunRecords].
abstract class SynthesisRunHistoryStore {
  /// Never throws: content that cannot be read is an empty history.
  Future<List<SynthesisRunRecord>> read();

  /// Adds [record] as the newest and drops the oldest beyond [maxSynthesisRunRecords]. Content that
  /// cannot be read is replaced.
  Future<void> append(SynthesisRunRecord record);
}

class SharedPreferencesSynthesisRunHistoryStore implements SynthesisRunHistoryStore {
  static const _key = 'synthesis.runHistory';

  /// One JSON string: a list of [SynthesisRunRecord.toJson] maps. An entry that cannot be read is
  /// skipped, so one damaged record does not cost the others.
  @override
  Future<List<SynthesisRunRecord>> read() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_key);
      if (raw == null) return [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      final records = <SynthesisRunRecord>[];
      for (final entry in decoded) {
        try {
          records.add(SynthesisRunRecord.fromJson((entry as Map).cast<String, Object?>()));
        } catch (_) {
          // This entry only.
        }
      }
      return records.length <= maxSynthesisRunRecords
          ? records
          : records.sublist(records.length - maxSynthesisRunRecords);
    } catch (_) {
      return [];
    }
  }

  @override
  Future<void> append(SynthesisRunRecord record) async {
    final all = [...await read(), record];
    final kept = all.length <= maxSynthesisRunRecords ? all : all.sublist(all.length - maxSynthesisRunRecords);
    await (await SharedPreferences.getInstance()).setString(_key, jsonEncode([for (final r in kept) r.toJson()]));
  }
}

class InMemorySynthesisRunHistoryStore implements SynthesisRunHistoryStore {
  final List<SynthesisRunRecord> _records;

  InMemorySynthesisRunHistoryStore([Iterable<SynthesisRunRecord> records = const []]) : _records = [...records];

  @override
  Future<List<SynthesisRunRecord>> read() async => List.of(_records);

  @override
  Future<void> append(SynthesisRunRecord record) async {
    _records.add(record);
    if (_records.length > maxSynthesisRunRecords) {
      _records.removeRange(0, _records.length - maxSynthesisRunRecords);
    }
  }
}

final synthesisRunHistoryStoreProvider =
    Provider<SynthesisRunHistoryStore>((ref) => SharedPreferencesSynthesisRunHistoryStore());

/// The stored history, read once and again after every [record].
class SynthesisRunHistoryNotifier extends AsyncNotifier<List<SynthesisRunRecord>> {
  @override
  Future<List<SynthesisRunRecord>> build() => ref.read(synthesisRunHistoryStoreProvider).read();

  /// Stores [record] and refreshes everything that reads the history.
  Future<void> record(SynthesisRunRecord record) async {
    await ref.read(synthesisRunHistoryStoreProvider).append(record);
    ref.invalidateSelf();
  }
}

final synthesisRunHistoryProvider =
    AsyncNotifierProvider<SynthesisRunHistoryNotifier, List<SynthesisRunRecord>>(SynthesisRunHistoryNotifier.new);

/// How long a run is likely to take, from the earlier runs of this phone.
///
/// [typicalSeconds] is the median: the screen says "usually about N min" from it alone. One slow
/// run among a few (the first run after an install, a run that was slowed down) cannot move a
/// median: 80, 85 and 432 seconds give 85.
///
/// [lowSeconds] and [highSeconds] are the 10th and 90th percentile, four runs of five between them,
/// and only given once at least ten runs back the figure ([minRunsForRange]): with fewer, a
/// percentile leans towards the shortest or longest run, so a range would only repeat the one
/// unusual run. The screen says "usually N to M min" from them. When given,
/// `low <= typical <= high`, all whole seconds and at least 1.
typedef SynthesisEstimate = ({int typicalSeconds, int? lowSeconds, int? highSeconds});

/// How many earlier runs an estimate needs before the app says anything.
const int _minRunsForEstimate = 3;

/// How many earlier runs the figure of an estimate must come from before it gives a range.
const int minRunsForRange = 10;

/// The range of an estimate: the 10th to the 90th percentile of the earlier runs.
const double _lowQuantile = 0.1;
const double _highQuantile = 0.9;

/// The least words a run is counted as: a run of a few words is not a few words' worth of time, the
/// model has to load and read its instructions first.
const int _wordFloor = 20;

/// How long a run of [words] words with [modelFile] is likely to take, from the earlier runs in
/// [history] (see the library comment: only this phone's own runs, no built-in speed). Null when
/// fewer than 3 runs of [modelFile] are known.
///
/// 1. Only the runs of [modelFile] count. When at least 3 of them started in the same place as
///    asked ([foreground]), only those; the engine is about twice as slow in the background.
/// 2. When at least 3 of those runs read between half and twice [words], the figure comes from
///    THEIR seconds: the median is the typical time, the 10th and 90th percentile the range.
/// 3. Otherwise each run gives its rate, `seconds / max(words, 20)`, and the figure comes from the
///    rates of all the runs of the pool, times `max(words, 20)`.
///
/// The range holds four runs of five, because the screen says "usually" and that must be true for
/// most runs (the middle half would leave every second run outside it); it is only given when at
/// least [minRunsForRange] runs back the figure (the similar ones in 2, the pool in 3).
/// Percentiles are linear interpolations of the sorted values. See [SynthesisEstimate].
SynthesisEstimate? estimateRun({
  required List<SynthesisRunRecord> history,
  required String modelFile,
  required int words,
  required bool foreground,
}) {
  var pool = [for (final r in history) if (r.modelFile == modelFile) r];
  final sameForeground = [for (final r in pool) if (r.foreground == foreground) r];
  if (sameForeground.length >= _minRunsForEstimate) pool = sameForeground;
  if (pool.length < _minRunsForEstimate) return null;

  final similar = [for (final r in pool) if (r.words * 2 >= words && r.words <= words * 2) r];
  if (similar.length >= _minRunsForEstimate) {
    return _estimate([for (final r in similar) r.seconds.toDouble()], 1);
  }
  final size = words < _wordFloor ? _wordFloor : words;
  return _estimate([for (final r in pool) r.seconds / (r.words < _wordFloor ? _wordFloor : r.words)], size);
}

/// The estimate of [values] (seconds, or seconds a word) times [scale].
SynthesisEstimate _estimate(List<double> values, int scale) {
  final typical = max(1, (_percentile(values, 0.5) * scale).round());
  if (values.length < minRunsForRange) return (typicalSeconds: typical, lowSeconds: null, highSeconds: null);
  return (
    typicalSeconds: typical,
    lowSeconds: max(1, min(typical, (_percentile(values, _lowQuantile) * scale).round())),
    highSeconds: max(typical, (_percentile(values, _highQuantile) * scale).round()),
  );
}

/// The [p] quantile (0 to 1) of [values] by linear interpolation between the closest ranks.
double _percentile(List<double> values, double p) {
  final sorted = [...values]..sort();
  final position = p * (sorted.length - 1);
  final below = position.floor();
  final above = position.ceil();
  return sorted[below] + (sorted[above] - sorted[below]) * (position - below);
}

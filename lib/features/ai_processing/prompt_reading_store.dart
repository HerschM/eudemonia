import 'dart:io';

import 'package:eudaemonia/core/hashing/sha256.dart';

import 'reading_seal.dart';

/// Where the model's readings of fixed prompt texts are kept between runs (IMPLEMENTATION.md 4.D):
/// one file per reading at `<root>/<modelKey>/<hash of its tokens>.reading`.
///
/// A reading is only valid for the model, the context and the engine build it was made with, so
/// those are in [modelKey] (see [modelKeyFor]) and the readings of another key are never found.
/// The files are a cache: any of them may be missing at any time (Android may clear the cache
/// directory), and the total under [root] is kept within [maxBytes]. A file ends with a seal
/// ([sealBytes], see [ReadingSeal]) put there before it gets its name, and [isIntact] says
/// whether a file is still whole: a restore is only worth trying on one that is.
///
/// Files only: what is in a reading, and whether a text may be kept at all, is decided by
/// `LlmGenerationLoop`. One writer at a time (the worker isolate that holds the model); all calls
/// are synchronous file work and belong on that isolate.
class PromptReadingStore {
  static const String _extension = '.reading';
  static const String _temporarySuffix = '.tmp';

  /// The size of the seal at the end of every reading file.
  static const int sealBytes = ReadingSeal.bytes;

  final String root;
  final String modelKey;

  /// The most bytes all files under [root] may take after a save.
  final int maxBytes;

  /// Hashes of readings larger than [maxBytes]: they are not written again by this store.
  final Set<String> _tooLarge = {};

  PromptReadingStore({required String root, required this.modelKey, required this.maxBytes})
      : root = root.length > 1 && root.endsWith('/') ? root.substring(0, root.length - 1) : root {
    if (modelKey.isEmpty || modelKey == '.' || modelKey == '..' || modelKey.contains(RegExp(r'[/\\]'))) {
      throw ArgumentError.value(modelKey, 'modelKey', 'must be one path segment');
    }
  }

  /// The key of everything a reading depends on besides its tokens: the model file at [modelPath]
  /// (name, size in bytes, time of last change), the context size, the prompt chunk size (a
  /// reading is cut along the chunk grid) and [buildTag], which the app sets to its build number
  /// so that every update of the app starts without readings. One path segment.
  ///
  /// Throws [FileSystemException] when the model file cannot be read.
  static String modelKeyFor({
    required String modelPath,
    required int contextSize,
    required int chunkTokens,
    required String buildTag,
  }) {
    final stat = File(modelPath).statSync();
    if (stat.type == FileSystemEntityType.notFound) {
      throw FileSystemException('The model file is missing', modelPath);
    }
    final name = modelPath.substring(modelPath.lastIndexOf('/') + 1);
    final key = '$name-${stat.size}-${stat.modified.millisecondsSinceEpoch}-ctx$contextSize-chunk$chunkTokens-build$buildTag';
    return key.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  }

  /// SHA-256 of [tokens], each as four bytes with the lowest first, in hex.
  static String tokensHash(List<int> tokens) => sha256Hex([
        for (final t in tokens) ...[t & 0xff, (t >> 8) & 0xff, (t >> 16) & 0xff, (t >> 24) & 0xff],
      ]);

  String get _directory => '$root/$modelKey';

  /// The file of the reading of [tokens], whether it exists or not.
  String pathOf(List<int> tokens) => '$_directory/${tokensHash(tokens)}$_extension';

  /// The file that holds the reading of [tokens], or null when there is none (also when the
  /// directory cannot be read).
  String? find(List<int> tokens) {
    final path = pathOf(tokens);
    try {
      return File(path).existsSync() ? path : null;
    } on FileSystemException {
      return null;
    }
  }

  /// Whether the file of the reading of [tokens] is there and whole: its content is what its seal
  /// says. False for a file that is missing, cut short, changed or written without a seal. Reads
  /// the whole file once.
  bool isIntact(List<int> tokens) => ReadingSeal.isIntact(File(pathOf(tokens)));

  /// Keeps the reading of [tokens]: [write] is given a temporary path to write it to, and the
  /// file gets its seal and its name only once [write] has returned, so a reading that is found
  /// is always complete and sealed. Then the files under [root] are brought within [maxBytes]: whole directories of
  /// other model keys first (the one used longest ago first), then the readings of this key used
  /// longest ago, the one just saved last. A reading larger than [maxBytes] is therefore not
  /// kept, and this store does not write it a second time.
  ///
  /// Throws what [write] throws, or [FileSystemException]; nothing of the failed write is left.
  void save(List<int> tokens, void Function(String path) write) {
    final hash = tokensHash(tokens);
    if (_tooLarge.contains(hash)) return;
    final directory = Directory(_directory)..createSync(recursive: true);
    _deleteLeftovers(directory);
    final target = '${directory.path}/$hash$_extension';
    final temporary = File('$target$_temporarySuffix');
    try {
      write(temporary.path);
      if (!temporary.existsSync()) throw FileSystemException('The reading was not written', temporary.path);
      ReadingSeal.apply(temporary);
      temporary.renameSync(target);
    } catch (_) {
      _deleteQuietly(temporary);
      rethrow;
    }
    if (!_keepWithinLimit(target)) _tooLarge.add(hash);
  }

  /// Marks the reading of [tokens] as used now. Does nothing when there is none.
  void touch(List<int> tokens) {
    try {
      File(pathOf(tokens)).setLastModifiedSync(DateTime.now());
    } on FileSystemException {
      // Missing or not writable: its place in the order of use stays as it is.
    }
  }

  /// Deletes the reading of [tokens]. Does nothing when there is none.
  void delete(List<int> tokens) => _deleteQuietly(File(pathOf(tokens)));

  /// Deletes every reading of every model key under [root]. Asynchronous, so it can be called
  /// from the user interface; a store over [root] keeps working afterwards.
  static Future<void> deleteAll(String root) async {
    final directory = Directory(root);
    if (await directory.exists()) await directory.delete(recursive: true);
  }

  /// Removes temporary files of writes that never finished (the process was killed meanwhile).
  static void _deleteLeftovers(Directory directory) {
    try {
      for (final entry in directory.listSync(followLinks: false)) {
        if (entry is File && entry.path.endsWith(_temporarySuffix)) _deleteQuietly(entry);
      }
    } on FileSystemException {
      // Left for the next save.
    }
  }

  static void _deleteQuietly(FileSystemEntity entry) {
    try {
      entry.deleteSync(recursive: true);
    } on FileSystemException {
      // Already gone, or not deletable now.
    }
  }

  /// Deletes files until everything under [root] takes at most [maxBytes]; false when [saved],
  /// the reading just written, had to go too. A file that cannot be read or deleted is skipped.
  bool _keepWithinLimit(String saved) {
    try {
      final others = <_Kept>[];
      final own = <_Kept>[];
      var savedBytes = 0;
      for (final entry in Directory(root).listSync(followLinks: false)) {
        if (entry.path.substring(entry.path.lastIndexOf('/') + 1) == modelKey) {
          for (final file in Directory(_directory).listSync(followLinks: false)) {
            final kept = _Kept.of(file);
            if (file.path == saved) {
              savedBytes = kept.bytes;
            } else {
              own.add(kept);
            }
          }
        } else {
          others.add(_Kept.of(entry));
        }
      }
      var total = savedBytes;
      for (final kept in [...others, ...own]) {
        total += kept.bytes;
      }
      int byLastUse(_Kept a, _Kept b) => a.lastUsed.compareTo(b.lastUsed);
      for (final kept in [...others..sort(byLastUse), ...own..sort(byLastUse)]) {
        if (total <= maxBytes) return true;
        _deleteQuietly(kept.entry);
        total -= kept.bytes;
      }
      if (total <= maxBytes) return true;
      _deleteQuietly(File(saved));
      return false;
    } on FileSystemException {
      return true;
    }
  }
}

/// A file or directory under the store's root: its size and when it was last used (for a
/// directory, the bytes of all its files and the latest use of any of them).
class _Kept {
  final FileSystemEntity entry;
  final int bytes;
  final DateTime lastUsed;

  _Kept(this.entry, this.bytes, this.lastUsed);

  factory _Kept.of(FileSystemEntity entry) {
    final files = entry is Directory
        ? entry.listSync(recursive: true, followLinks: false).whereType<File>().toList()
        : [if (entry is File) entry];
    var bytes = 0;
    var lastUsed = DateTime.fromMillisecondsSinceEpoch(0);
    for (final file in files) {
      final stat = file.statSync();
      if (stat.type == FileSystemEntityType.notFound) continue;
      bytes += stat.size;
      if (stat.modified.isAfter(lastUsed)) lastUsed = stat.modified;
    }
    return _Kept(entry, bytes, lastUsed);
  }
}

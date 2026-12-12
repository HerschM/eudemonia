import 'package:eudaemonia/features/hints/domain/hint.dart';

/// Which hints the user has dismissed, and whether that has been read from storage yet. Until it has,
/// no hint is due: one dismissed long ago must not flash on the screen while the answer is on its way.
class DismissedHints {
  final bool loaded;
  final Set<Hint> dismissed;

  const DismissedHints({this.loaded = false, this.dismissed = const {}});

  /// Every hint dismissed: what an unreadable storage means, so that nothing nags on every start.
  DismissedHints.all() : this(loaded: true, dismissed: Set.unmodifiable(Hint.values));

  bool contains(Hint hint) => dismissed.contains(hint);

  DismissedHints copyWith({bool? loaded, Set<Hint>? dismissed}) =>
      DismissedHints(loaded: loaded ?? this.loaded, dismissed: dismissed ?? this.dismissed);
}

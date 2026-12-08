/// Why a Synthesis run was started. Only runs on new thoughts are ever limited; rewrites of existing
/// notes (style, write again, merge, move out, a folder move) are not Synthesis runs at all.
enum SynthesisRunCause {
  /// One of the app's own triggers.
  automatic,

  /// The user pressed the Synthesize button.
  userSynthesizeNow,

  /// The user edited or deleted a thought, which only rewrites notes that already exist. Never
  /// starts or spends a free Synthesis.
  userEdit,
}

/// What a Synthesis run may work on.
sealed class SynthesisGrant {
  const SynthesisGrant();
}

/// New thoughts and rewrites, without limit.
class GrantEverything extends SynthesisGrant {
  const GrantEverything();

  @override
  bool operator ==(Object other) => other is GrantEverything;

  @override
  int get hashCode => (GrantEverything).hashCode;
}

/// Rewrites, and new thoughts captured up to and including [coveredUntil] (a free Synthesis).
/// Thoughts captured later wait for the next free Synthesis or for an upgrade.
class GrantCoveredThoughts extends SynthesisGrant {
  const GrantCoveredThoughts(this.coveredUntil);

  final DateTime coveredUntil;

  @override
  bool operator ==(Object other) => other is GrantCoveredThoughts && other.coveredUntil == coveredUntil;

  @override
  int get hashCode => Object.hash(GrantCoveredThoughts, coveredUntil);
}

/// Rewrites of existing notes only; no new thought may be synthesized. [nextFreeAt] is when the next
/// free Synthesis becomes available (the current time if it already is).
class GrantRewritesOnly extends SynthesisGrant {
  const GrantRewritesOnly(this.nextFreeAt);

  final DateTime nextFreeAt;

  @override
  bool operator ==(Object other) => other is GrantRewritesOnly && other.nextFreeAt == nextFreeAt;

  @override
  int get hashCode => Object.hash(GrantRewritesOnly, nextFreeAt);
}

/// The seam a Synthesis run asks before it works. Call [admit] when the run starts; call
/// [newThoughtsCommitted] only for a run granted new thoughts, at the moment it first commits to
/// synthesizing any of them (that is when a free Synthesis is spent).
abstract class SynthesisAdmission {
  SynthesisGrant admit({required SynthesisRunCause cause, required DateTime now});

  void newThoughtsCommitted({required DateTime now});
}

/// Admits everything and keeps no state: Synthesis without any limit.
class UnlimitedAdmission implements SynthesisAdmission {
  const UnlimitedAdmission();

  @override
  SynthesisGrant admit({required SynthesisRunCause cause, required DateTime now}) => const GrantEverything();

  @override
  void newThoughtsCommitted({required DateTime now}) {}
}

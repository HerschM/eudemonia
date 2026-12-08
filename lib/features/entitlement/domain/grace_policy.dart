import 'entitlement.dart';

/// How long each paid tier keeps working without a successful check with Google Play.
class GracePolicy {
  const GracePolicy({this.subscriptionGrace = const Duration(days: 7)});

  static const GracePolicy standard = GracePolicy();

  /// A monthly plan keeps working this long after the last successful check.
  final Duration subscriptionGrace;

  /// How long [tier] may go unchecked: null means without limit (a lifetime purchase; early access
  /// is a local flag that is never checked). A free tier has nothing to keep, so none.
  Duration? graceFor(EntitlementTier tier) => switch (tier) {
        EntitlementTier.subscribed => subscriptionGrace,
        EntitlementTier.lifetime || EntitlementTier.earlyAccess => null,
        EntitlementTier.free => Duration.zero,
      };

  /// Whether a [tier] last confirmed at [lastConfirmedAt] may still be honoured at [now]. The grace
  /// is half-open: it covers the moment of the check and ends exactly [graceFor] later.
  bool isWithinGrace({required EntitlementTier tier, required DateTime lastConfirmedAt, required DateTime now}) {
    final grace = graceFor(tier);
    if (grace == null) return true;
    return now.isBefore(lastConfirmedAt.add(grace));
  }
}

/// How much Synthesis an unpaid user gets. Only Synthesis of new thoughts is ever limited.
abstract final class AllowancePolicy {
  /// Length of the free trial, from first use: unlimited Synthesis. To be fixed before launch
  /// (one to two weeks).
  static const int trialDays = 14;
  static const Duration trial = Duration(days: trialDays);

  /// After the trial, one free Synthesis is available in every window of this length, counted from
  /// when the previous one STARTED.
  static const int windowDays = 7;
  static const Duration window = Duration(days: windowDays);

  /// Free Syntheses per window. The ledger keeps one start time, so this is the shape of the state,
  /// not a setting.
  static const int passesPerWindow = 1;
}

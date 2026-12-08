import '../../billing/domain/store_purchase.dart';

/// A purchase as Play reported it, with the verdict of the signature check done elsewhere. The
/// resolver trusts only a purchase whose [verified] is true.
class VerifiedPurchase {
  const VerifiedPurchase({required this.purchase, required this.verified});

  final StorePurchase purchase;
  final bool verified;
}

/// What Play said when asked what the account owns. "Nothing owned" and "could not ask" are different
/// answers and only the first may take a paid tier away.
sealed class PlayAnswer {
  const PlayAnswer();
}

class PlayAnswerOk extends PlayAnswer {
  const PlayAnswerOk(this.purchases);

  /// Everything the account owns; empty means nothing.
  final List<VerifiedPurchase> purchases;
}

class PlayAnswerUnavailable extends PlayAnswer {
  const PlayAnswerUnavailable();
}

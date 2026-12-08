enum StorePurchaseState { purchased, pending }

/// A purchase on this Google account as Play reports it. Nothing here is trusted until the signature
/// over [signedData] has been checked; both are kept as the opaque strings Play delivered.
class StorePurchase {
  const StorePurchase({
    required this.productId,
    required this.state,
    required this.purchasedAt,
    required this.acknowledged,
    required this.purchaseToken,
    required this.signedData,
    required this.signature,
  });

  final String productId;
  final StorePurchaseState state;
  final DateTime purchasedAt;

  /// Play refunds a purchase that is not acknowledged within three days.
  final bool acknowledged;

  /// Identifies the purchase to Play; needed to acknowledge it.
  final String purchaseToken;

  /// The purchase as the JSON Play signed.
  final String signedData;

  /// Play's signature over [signedData].
  final String signature;

  StorePurchase copyWith({StorePurchaseState? state, bool? acknowledged}) => StorePurchase(
        productId: productId,
        state: state ?? this.state,
        purchasedAt: purchasedAt,
        acknowledged: acknowledged ?? this.acknowledged,
        purchaseToken: purchaseToken,
        signedData: signedData,
        signature: signature,
      );

  @override
  bool operator ==(Object other) =>
      other is StorePurchase &&
      other.productId == productId &&
      other.state == state &&
      other.purchasedAt == purchasedAt &&
      other.acknowledged == acknowledged &&
      other.purchaseToken == purchaseToken &&
      other.signedData == signedData &&
      other.signature == signature;

  @override
  int get hashCode => Object.hash(productId, state, purchasedAt, acknowledged, purchaseToken, signedData, signature);
}

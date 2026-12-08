enum StoreProductKind { oneTime, subscription }

/// A product as Google Play describes it for display, with the price in the user's currency.
class StoreProduct {
  const StoreProduct({
    required this.id,
    required this.kind,
    required this.title,
    required this.formattedPrice,
    this.basePlanId,
  });

  final String id;
  final StoreProductKind kind;
  final String title;

  /// The price exactly as Play formats it (currency symbol and tax included); never parsed.
  final String formattedPrice;

  /// The base plan of a subscription; null for a one-time product.
  final String? basePlanId;

  @override
  bool operator ==(Object other) =>
      other is StoreProduct &&
      other.id == id &&
      other.kind == kind &&
      other.title == title &&
      other.formattedPrice == formattedPrice &&
      other.basePlanId == basePlanId;

  @override
  int get hashCode => Object.hash(id, kind, title, formattedPrice, basePlanId);
}

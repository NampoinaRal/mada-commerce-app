import '../../../l10n/app_localizations.dart';
import '../../data/catalog/price.dart';
import '../../data/catalog/product.dart';

/// Price of [product] as shown to the member.
String productPriceLabel(AppLocalizations l10n, Product product) {
  if (product.type == ProductType.variable) {
    return l10n.productPricePerVariation;
  }
  if (product.priceType == PriceType.onRequest) {
    return l10n.productPriceOnRequest;
  }
  return product.regularPrice == null
      ? '—'
      : formatPrice(product.regularPrice!);
}

/// Name of [product], or a placeholder when it has none.
String productName(AppLocalizations l10n, Product product) =>
    product.name.trim().isEmpty ? l10n.productUnnamed : product.name;

/// Explanation of a compatibility reason of the API.
String compatibilityReason(AppLocalizations l10n, String reason) =>
    switch (reason) {
      'unsupported_type' => l10n.reasonUnsupportedType,
      'invalid_price' => l10n.reasonInvalidPrice,
      'price_on_request_has_price' => l10n.reasonOnRequestHasPrice,
      'sale_price_not_supported' => l10n.reasonSalePrice,
      'parent_price_not_supported' => l10n.reasonParentPrice,
      'invalid_variation_attributes' => l10n.reasonVariationAttributes,
      'no_valid_variation' => l10n.reasonNoValidVariation,
      _ => l10n.reasonOther,
    };

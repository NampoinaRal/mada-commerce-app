/// Prices in ariary (MGA): whole numbers, without decimals.
library;

const _nbsp = ' ';

/// [amount] as shown to buyers on the shop, such as "15 000 Ar".
///
/// Groups of three digits are separated by non-breaking spaces, as on the
/// public pages of the shop.
String formatPrice(String amount) {
  final grouped = amount.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => _nbsp,
  );
  return '$grouped${_nbsp}Ar';
}

/// A price typed by the member, with the spaces between groups removed.
///
/// Returns the digits when the value holds only digits and spaces, and the
/// trimmed value otherwise, so that the shop explains what is wrong.
String normalizePrice(String typed) {
  final compact = typed.replaceAll(RegExp(r'[\s  ]'), '');
  return RegExp(r'^\d+$').hasMatch(compact) ? compact : typed.trim();
}

/// Whether [price], once normalised, is a valid fixed price: a whole number
/// of ariary greater than zero.
bool isValidPrice(String price) =>
    RegExp(r'^\d+$').hasMatch(price) && RegExp('[1-9]').hasMatch(price);

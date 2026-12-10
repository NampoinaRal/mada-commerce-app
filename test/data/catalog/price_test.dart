import 'package:flutter_test/flutter_test.dart';
import 'package:madacommerce/src/data/catalog/price.dart';

void main() {
  test('shows ariary with non-breaking spaces between groups', () {
    expect(formatPrice('15000'), '15 000 Ar');
    expect(formatPrice('1250000'), '1 250 000 Ar');
    expect(formatPrice('500'), '500 Ar');
  });

  test('reads a typed price with spaces between groups', () {
    expect(normalizePrice(' 15 000 '), '15000');
    expect(normalizePrice('15 000'), '15000');
    expect(normalizePrice('12500.50'), '12500.50');
  });

  test('accepts whole numbers of ariary greater than zero', () {
    expect(isValidPrice('12500'), isTrue);
    expect(isValidPrice('0'), isFalse);
    expect(isValidPrice('000'), isFalse);
    expect(isValidPrice('12500.50'), isFalse);
    expect(isValidPrice('-100'), isFalse);
    expect(isValidPrice(''), isFalse);
  });
}

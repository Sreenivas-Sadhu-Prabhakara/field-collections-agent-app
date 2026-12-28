import 'package:field_collections/domain/money.dart';
import 'package:flutter_test/flutter_test.dart';

int? ok(String s) => parseAmount(s).minor;
String? why(String s) => parseAmount(s).error;

void main() {
  group('parseAmount reads what was meant, or refuses', () {
    test('plain amounts and two decimals', () {
      expect(ok('1250'), 125000);
      expect(ok('1250.5'), 125050);
      expect(ok('1250.05'), 125005);
      expect(ok('0.01'), 1);
      expect(ok(' ₹500 '), 50000);
      expect(ok('Rs. 500'), 50000);
      expect(ok('₱80.50'), 8050);
      expect(ok('P200'), 20000);
      expect(ok('PHP 200'), 20000);
      expect(ok('500/-'), 50000);
    });

    test('Indian and international thousands grouping are both accepted', () {
      expect(ok('1,00,000'), 10000000);
      expect(ok('12,34,567.89'), 123456789);
      expect(ok('100,000'), 10000000);
      expect(ok('1,234,567'), 123456700);
      expect(ok('12,345'), 1234500);
    });

    test('a decimal comma or misplaced group is refused, quoting the input', () {
      for (final bad in ['1,5', '80,50', '1,00,00', '1,000,00', '10,0000', ',500', '500,']) {
        expect(ok(bad), isNull, reason: bad);
        expect(why(bad), contains('“$bad”'), reason: bad);
      }
      expect(why('80,50'), contains('point for paise'));
    });

    test('a third decimal is refused, not rounded', () {
      expect(ok('10.005'), isNull);
      expect(why('10.005'), contains('more than two digits'));
      expect(ok('10.'), isNull);
    });

    test('zero, negative, words and huge amounts are refused', () {
      expect(why(''), 'Enter an amount.');
      expect(ok('0'), isNull);
      expect(ok('0.00'), isNull);
      expect(why('-50'), contains('negative'));
      expect(ok('fifty'), isNull);
      expect(ok('1 000'), isNull);
      expect(ok('10000000.00'), 1000000000);
      expect(ok('10000000.01'), isNull);
      expect(ok('99999999999999999999'), isNull);
    });
  });

  test('formatMoney uses each country’s grouping and always two decimals', () {
    expect(formatMoney(12345678, Currency.inr), '₹1,23,456.78');
    expect(formatMoney(12345678, Currency.php), '₱123,456.78');
    expect(formatMoney(100, Currency.inr), '₹1.00');
    expect(formatMoney(-5000, Currency.php), '-₱50.00');
    expect(minorToDecimal(5), '0.05');
    expect(minorToDecimal(-125050), '-1250.50');
  });
}

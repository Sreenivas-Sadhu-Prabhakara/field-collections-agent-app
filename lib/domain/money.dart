/// Money for the collections book.
///
/// Every amount is a whole number of minor units in an `int`: paise for the
/// rupee, centavos for the peso. Never a `double`, so a day of collections
/// adds up to the exact paisa.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

/// The two countries the app is built for. The country decides the currency
/// and which payment modes and contact-hours rules are offered.
enum Country {
  india('IN', 'India'),
  philippines('PH', 'Philippines');

  const Country(this.code, this.label);
  final String code;
  final String label;

  Currency get currency => this == india ? Currency.inr : Currency.php;

  static Country fromCode(String? code) =>
      code == 'PH' ? Country.philippines : Country.india;
}

enum Currency {
  inr('INR', '₹', indianGrouping: true),
  php('PHP', '₱', indianGrouping: false);

  const Currency(this.code, this.symbol, {required this.indianGrouping});
  final String code;
  final String symbol;

  /// India writes 12,34,567; the Philippines writes 1,234,567.
  final bool indianGrouping;
}

/// The largest single collection or due the app accepts: 1,00,00,000.00
/// (one crore rupees / ten million pesos) in minor units. Anything bigger on
/// a field receipt is a slipped finger.
const int maxAmountMinor = 1000000000;

String _group(String digits, bool indian) {
  if (digits.length <= 3) return digits;
  final last3 = digits.substring(digits.length - 3);
  var rest = digits.substring(0, digits.length - 3);
  final size = indian ? 2 : 3;
  final parts = <String>[];
  while (rest.length > size) {
    parts.insert(0, rest.substring(rest.length - size));
    rest = rest.substring(0, rest.length - size);
  }
  parts.insert(0, rest);
  return '${parts.join(',')},$last3';
}

/// `₹1,25,000.00`, `₱1,250.50`. Always two decimals on a receipt, so the
/// reader never has to guess whether "1,250" lost its paise.
String formatMoney(int minor, Currency currency, {bool symbol = true}) {
  final negative = minor < 0;
  final abs = negative ? -minor : minor;
  final major = _group((abs ~/ 100).toString(), currency.indianGrouping);
  final frac = (abs % 100).toString().padLeft(2, '0');
  return '${negative ? '-' : ''}${symbol ? currency.symbol : ''}$major.$frac';
}

/// `1250.00` with no symbol or grouping, for the handover file, so a
/// spreadsheet reads it back as the same number.
String minorToDecimal(int minor) {
  final negative = minor < 0;
  final abs = negative ? -minor : minor;
  return '${negative ? '-' : ''}${abs ~/ 100}.${(abs % 100).toString().padLeft(2, '0')}';
}

/// The outcome of reading a typed amount: minor units, or a sentence saying
/// what was wrong with what was typed.
class AmountParse {
  const AmountParse.ok(int this.minor) : error = null;
  const AmountParse.bad(String this.error) : minor = null;
  final int? minor;
  final String? error;
  bool get isOk => minor != null;
}

final RegExp _plain = RegExp(r'^\d+$');
final RegExp _indian = RegExp(r'^\d{1,2}(,\d{2})*,\d{3}$');
final RegExp _international = RegExp(r'^\d{1,3}(,\d{3})+$');
final RegExp _prefix = RegExp(r'^(₹|₱|rs\.?|inr|php|p)\s*', caseSensitive: false);

/// Reads an amount typed by an agent or written in the office's list.
///
/// A comma is accepted only as a well-formed thousands separator, in Indian
/// (1,00,000) or international (100,000) grouping. `1,5`, `80,50` and
/// `1,00,00` are refused with a message quoting what was typed, never read as
/// 15, 8050 or 10000. At most two decimals; a third is refused, not rounded.
/// Zero and negative amounts are refused: a collection or a due is money.
AmountParse parseAmount(String raw) {
  final typed = raw.trim();
  if (typed.isEmpty) return const AmountParse.bad('Enter an amount.');
  var s = typed.replaceFirst(_prefix, '');
  if (s.endsWith('/-')) s = s.substring(0, s.length - 2);
  s = s.trim();
  if (s.startsWith('-')) {
    return AmountParse.bad('“$typed” is negative. Enter the amount received.');
  }
  final dot = s.indexOf('.');
  final whole = dot < 0 ? s : s.substring(0, dot);
  final frac = dot < 0 ? '' : s.substring(dot + 1);
  if (dot >= 0 && !RegExp(r'^\d{1,2}$').hasMatch(frac)) {
    return AmountParse.bad(
      '“$typed” has ${frac.isEmpty ? 'no digits' : 'more than two digits'} '
      'after the point. Write it like 1250 or 1250.50.',
    );
  }
  if (whole.contains(',')) {
    if (!_indian.hasMatch(whole) && !_international.hasMatch(whole)) {
      return AmountParse.bad(
        '“$typed” is not a number this app can read safely: a comma must '
        'separate thousands, like 1,00,000 or 100,000. Type it without '
        'commas, and use a point for paise or centavos.',
      );
    }
  } else if (!_plain.hasMatch(whole)) {
    return AmountParse.bad('“$typed” is not an amount. Write it like 1250.');
  }
  final digits = whole.replaceAll(',', '');
  if (digits.length > 9) {
    return AmountParse.bad('“$typed” is too large for one entry.');
  }
  final minor = int.parse(digits) * 100 + (frac.isEmpty ? 0 : int.parse(frac.padRight(2, '0')));
  if (minor == 0) return AmountParse.bad('“$typed” is zero.');
  if (minor > maxAmountMinor) {
    return AmountParse.bad('“$typed” is too large for one entry.');
  }
  return AmountParse.ok(minor);
}

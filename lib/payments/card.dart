import 'package:flutter/services.dart';

// Card details live only in the sheet's fields while paying: never saved, logged or sent anywhere but the gateway.

String digitsOf(String s) => s.replaceAll(RegExp(r'\D'), '');

/// The Luhn checksum every card number carries.
bool luhnValid(String number) {
  final d = digitsOf(number);
  if (d.length < 12) return false;
  var sum = 0;
  for (var i = 0; i < d.length; i++) {
    var n = d.codeUnitAt(d.length - 1 - i) - 48;
    if (i.isOdd) {
      n *= 2;
      if (n > 9) n -= 9;
    }
    sum += n;
  }
  return sum % 10 == 0;
}

enum CardBrand {
  visa('Visa', [13, 16, 19], 3),
  mastercard('Mastercard', [16], 3),
  rupay('RuPay', [16], 3),
  amex('Amex', [15], 4),
  unknown('Card', [12, 13, 14, 15, 16, 17, 18, 19], 3);

  const CardBrand(this.label, this.lengths, this.cvvLength);
  final String label;
  final List<int> lengths;
  final int cvvLength;
}

/// The card network from the number's first digits.
CardBrand cardBrand(String number) {
  final d = digitsOf(number);
  int head(int n) => d.length >= n ? int.parse(d.substring(0, n)) : -1;
  if (RegExp(r'^3[47]').hasMatch(d)) return CardBrand.amex;
  if (d.startsWith('4')) return CardBrand.visa;
  final h2 = head(2), h4 = head(4);
  if ((h2 >= 51 && h2 <= 55) || (h4 >= 2221 && h4 <= 2720)) return CardBrand.mastercard;
  if (RegExp(r'^(60|65|81|82|508|353|356)').hasMatch(d)) return CardBrand.rupay;
  return CardBrand.unknown;
}

/// Groups of 4 (Amex 4-6-5).
String formatCardNumber(String number) {
  final d = digitsOf(number);
  final groups = cardBrand(d) == CardBrand.amex ? [4, 6, 5] : [4, 4, 4, 4, 3];
  final out = <String>[];
  var i = 0;
  for (final g in groups) {
    if (i >= d.length) break;
    out.add(d.substring(i, (i + g).clamp(0, d.length)));
    i += g;
  }
  return out.join(' ');
}

String? cardNumberError(String number) {
  final d = digitsOf(number);
  if (d.isEmpty) return 'Enter your card number';
  if (!cardBrand(d).lengths.contains(d.length) || !luhnValid(d)) return 'Check the card number';
  return null;
}

/// MM/YY; a card is good through the last day of its expiry month.
String? expiryError(String mmyy, DateTime now) {
  final m = RegExp(r'^(\d\d)/(\d\d)$').firstMatch(mmyy.trim());
  if (m == null) return 'Enter expiry as MM/YY';
  final month = int.parse(m[1]!), year = 2000 + int.parse(m[2]!);
  if (month < 1 || month > 12) return 'Enter a real month (01–12)';
  if (DateTime(year, month + 1).isBefore(DateTime(now.year, now.month + 1)) ) return 'This card has expired';
  if (year > now.year + 20) return 'Check the expiry year';
  return null;
}

String? cvvError(String cvv, CardBrand brand) =>
    RegExp('^\\d{${brand.cvvLength}}\$').hasMatch(cvv) ? null : 'Enter the ${brand.cvvLength}-digit CVV';

/// Digits only, grouped as the brand prints them; the cursor stays after the same digit.
class CardNumberFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue v) {
    final d = digitsOf(v.text);
    final capped = d.substring(0, d.length.clamp(0, cardBrand(d) == CardBrand.amex ? 15 : 19));
    final text = formatCardNumber(capped);
    final before = digitsOf(v.text.substring(0, v.selection.end.clamp(0, v.text.length))).length.clamp(0, capped.length);
    var pos = 0, seen = 0;
    while (pos < text.length && seen < before) {
      if (text[pos] != ' ') seen++;
      pos++;
    }
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: pos));
  }
}

/// MM/YY: digits only, the slash added after the month.
class ExpiryFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue v) {
    var d = digitsOf(v.text);
    if (d.length > 4) d = d.substring(0, 4);
    final deleting = v.text.length < old.text.length;
    final text = d.length > 2 || (d.length == 2 && !deleting) ? '${d.substring(0, 2)}/${d.substring(2)}' : d;
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}

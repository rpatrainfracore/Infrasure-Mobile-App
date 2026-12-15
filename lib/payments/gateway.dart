import 'dart:math';

import 'card.dart';

enum PayStatus { success, pending, failed }

/// A bank for net banking: short code, display name, and whether it shows in the popular grid.
class Bank {
  const Bank(this.code, this.name, {this.short, this.popular = false});
  final String code, name;
  final String? short; // label under the popular grid's icon
  final bool popular;
}

const banks = [
  Bank('SBI', 'State Bank of India', short: 'SBI', popular: true),
  Bank('HDFC', 'HDFC Bank', short: 'HDFC', popular: true),
  Bank('ICICI', 'ICICI Bank', short: 'ICICI', popular: true),
  Bank('AXIS', 'Axis Bank', short: 'Axis', popular: true),
  Bank('KOTAK', 'Kotak Mahindra Bank', short: 'Kotak', popular: true),
  Bank('PNB', 'Punjab National Bank', short: 'PNB', popular: true),
  Bank('BOB', 'Bank of Baroda', short: 'BoB', popular: true),
  Bank('YES', 'Yes Bank', short: 'Yes', popular: true),
  Bank('CANARA', 'Canara Bank'),
  Bank('UNION', 'Union Bank of India'),
  Bank('BOI', 'Bank of India'),
  Bank('IDFC', 'IDFC FIRST Bank'),
  Bank('INDUSIND', 'IndusInd Bank'),
  Bank('FEDERAL', 'Federal Bank'),
  Bank('IDBI', 'IDBI Bank'),
  Bank('INDIAN', 'Indian Bank'),
];

/// What the resident asked to pay. Card details stay in memory for this one call.
class PaymentRequest {
  const PaymentRequest({required this.amount, required this.note, this.card, this.bank});
  final double amount;
  final String note;
  final CardDetails? card;
  final Bank? bank;

  @override
  String toString() => 'PaymentRequest(₹$amount, ${card != null ? 'card' : bank?.code})'; // never the card itself
}

class CardDetails {
  const CardDetails({required this.number, required this.name, required this.expiry, required this.cvv});
  final String number, name, expiry, cvv;
  CardBrand get brand => cardBrand(number);
  String get last4 => digitsOf(number).substring(digitsOf(number).length - 4);

  @override
  String toString() => 'CardDetails(${brand.label} •• $last4)'; // the number, expiry and CVV never print
}

class PaymentResult {
  const PaymentResult(this.status, {required this.via, this.ref, this.reason});
  final PayStatus status;
  final String via; // "Visa •• 1111", "HDFC Bank"
  final String? ref; // the gateway's payment ID
  final String? reason; // why it failed, for the resident
}

/// Pages a bank puts in front of the resident (3-D Secure OTP, the net banking login). A real gateway SDK shows
/// its own; the mock asks the app's sheet.
abstract class BankChallenge {
  /// The OTP the resident typed, or null if they cancelled.
  Future<String?> otp(String via, double amount);

  /// True if the resident approved on the bank page, false if the bank failed it, null if they closed it.
  Future<bool?> bankPage(Bank bank, double amount);
}

/// Takes a card or net banking payment through a payment gateway.
abstract class PaymentGateway {
  /// True while it only simulates payments (shown as "Test mode").
  bool get testMode;
  Future<PaymentResult> pay(PaymentRequest r, BankChallenge challenge);
}

// TODO(payments): RazorpayGateway (or Cashfree) once merchant keys exist: create the order on the backend,
// open the gateway's checkout with the order ID, and mark dues paid only after the backend verifies the
// payment signature / webhook. Card and bank data go to the gateway SDK only; the app never stores or logs them.

/// Test mode: card 4111 1111 1111 1111 succeeds after any 6-digit OTP, 4000 0000 0000 0002 is declined;
/// net banking succeeds or fails as chosen on the simulated bank page.
class MockPaymentGateway implements PaymentGateway {
  MockPaymentGateway({this.delay = const Duration(milliseconds: 900)});
  final Duration delay;

  static const successCard = '4111111111111111', declineCard = '4000000000000002';
  static final _rand = Random.secure();

  @override
  bool get testMode => true;

  String _ref() => 'pay_test_${List.generate(14, (_) => 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'[_rand.nextInt(32)]).join()}';

  @override
  Future<PaymentResult> pay(PaymentRequest r, BankChallenge challenge) async {
    await Future<void>.delayed(delay);
    final card = r.card, bank = r.bank;
    if (card != null) {
      final via = '${card.brand.label} •• ${card.last4}';
      final d = digitsOf(card.number);
      if (d == declineCard) return PaymentResult(PayStatus.failed, via: via, reason: 'Your bank declined this card.');
      if (d != successCard) return PaymentResult(PayStatus.failed, via: via, reason: 'Test mode takes test cards only.');
      final code = await challenge.otp(via, r.amount);
      if (code == null) return PaymentResult(PayStatus.failed, via: via, reason: 'You cancelled the payment.');
      await Future<void>.delayed(delay);
      return RegExp(r'^\d{6}$').hasMatch(code) ? PaymentResult(PayStatus.success, via: via, ref: _ref()) : PaymentResult(PayStatus.failed, via: via, reason: 'The OTP was not accepted.');
    }
    if (bank != null) {
      final ok = await challenge.bankPage(bank, r.amount);
      if (ok == null) return PaymentResult(PayStatus.failed, via: bank.name, reason: 'You cancelled the payment.');
      await Future<void>.delayed(delay);
      return ok ? PaymentResult(PayStatus.success, via: bank.name, ref: _ref()) : PaymentResult(PayStatus.failed, via: bank.name, reason: '${bank.name} could not complete the payment.');
    }
    throw ArgumentError('A card or a bank is needed');
  }
}

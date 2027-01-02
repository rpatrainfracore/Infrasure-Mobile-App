import 'dart:math';

import 'package:flutter/services.dart';

// TODO(payments): a resident's UPI app saying SUCCESS is not proof of payment. Verify every txn ref with the
// backend (payment gateway / bank callback) before marking dues paid, and pay a merchant UPI ID issued by the
// gateway instead of a society's personal UPI ID.

/// A UPI ID (VPA): handle@bank.
final vpaPattern = RegExp(r'^[a-zA-Z0-9.\-_]{2,256}@[a-zA-Z][a-zA-Z0-9]{2,64}$');

/// Null for a valid UPI ID, else what to tell the user.
String? vpaError(String v) {
  final s = v.trim();
  if (s.isEmpty) return 'Enter the UPI ID to pay to';
  if (RegExp(r'^\d{10}$').hasMatch(s)) return 'Enter the UPI ID linked to this number, e.g. 9876543210@ybl';
  if (!vpaPattern.hasMatch(s)) return 'Enter a valid UPI ID, e.g. society@okaxis';
  return null;
}

final _rand = Random.secure();

/// A reference for one payment attempt at a bill: "INF" + yyyyMMddHHmmss + the bill's id + 4 random, capital letters and
/// digits only, at most 35 characters (a long bill id is cut; the time and the random never are). One in [used] (the
/// references already made on this phone) is never made again: a new random is drawn.
String newBillRef(String billId, {DateTime? now, Set<String> used = const {}}) {
  final d = now ?? DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
  final id = billId.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
  final head = 'INF${d.year}${two(d.month)}${two(d.day)}${two(d.hour)}${two(d.minute)}${two(d.second)}${id.length <= 14 ? id : id.substring(0, 14)}';
  String ref;
  do {
    ref = head + List.generate(4, (_) => chars[_rand.nextInt(chars.length)]).join();
  } while (used.contains(ref));
  return ref;
}

/// The merchant category code the ERP sent ("upi_mcc"): four digits, else none.
String? upiMcc(String? v) => v != null && RegExp(r'^\d{4}$').hasMatch(v.trim()) ? v.trim() : null;

/// The upi://pay link the way NPCI's linking spec and the UPI apps want it, in this order: pa, pn, mc, am, cu, tn, tr. [mc]
/// (the merchant code) and [tr] (a merchant's order reference) are left out when null: a UPI ID that is not a registered
/// merchant's can be refused by the UPI apps for carrying [mc]. Each
/// value is cleaned first (see below) and encoded once. The UPI ID goes as it is, '@' included: some apps do not decode
/// "%40" in pa. The rest have spaces as %20 (some apps misread '+').
String upiUri({required String pa, required String pn, required double amount, required String tn, String? mc, String? tr}) {
  String enc(String v) => Uri.encodeComponent(v);
  return 'upi://pay?pa=${upiId(pa)}&pn=${enc(upiPayee(pn))}${mc == null ? '' : '&mc=$mc'}&am=${amount.toStringAsFixed(2)}&cu=INR&tn=${enc(upiNote(tn))}${tr == null ? '' : '&tr=${upiRef(tr)}'}';
}

String _squash(String v, int max) {
  final s = v.replaceAll(RegExp(r'\s+'), ' ').trim();
  return (s.length <= max ? s : s.substring(0, max)).trim();
}

/// The UPI ID: no space or line break around it, lower case.
String upiId(String v) => v.trim().toLowerCase();

/// The payee name: letters, digits, spaces and dots only (no brackets or other marks), at most 50 characters.
String upiPayee(String v) => _squash(v.replaceAll(RegExp(r'[^A-Za-z0-9 .]'), ' '), 50);

/// The note: plain ASCII (a long dash is a hyphen), at most 50 characters.
String upiNote(String v) => _squash(v.replaceAll(RegExp('[\u2010-\u2015\u2212]'), '-').replaceAll(RegExp(r'[^\x20-\x7E]'), ' '), 50);

/// The transaction reference: letters and digits only, at most 35 characters.
String upiRef(String v) {
  final s = v.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
  return s.length <= 35 ? s : s.substring(0, 35);
}

/// A payment link as lines for a debug log, one parameter each, the UPI ID masked (ab***@bank).
String describeUpiLink(String uri) {
  final u = Uri.tryParse(uri);
  if (u == null) return 'upi link: not a valid URI';
  final at = u.query.split('&').map((p) => p.split('=')).where((p) => p.length == 2);
  return [
    'upi link: ${u.scheme}://${u.host}',
    for (final p in at) '  ${p[0]} = ${p[0] == 'pa' ? maskUpiId(p[1]) : p[1]}  (raw, as sent)',
  ].join('\n');
}

/// "ab***@bank": the first two characters of the name part and the bank.
String maskUpiId(String v) {
  final i = v.indexOf('@');
  if (i < 0) return '***';
  return '${v.substring(0, i < 2 ? i : 2)}***${v.substring(i)}';
}

enum UpiStatus { success, pending, failed }

/// What the UPI app reported back.
class UpiResult {
  const UpiResult(this.status, {this.txnId, this.responseCode, this.approvalRef, this.txnRef});
  final UpiStatus status;
  final String? txnId, responseCode, approvalRef, txnRef;
}

/// Reads a UPI app's response ("txnId=…&responseCode=00&Status=SUCCESS&ApprovalRefNo=…"). Key case differs
/// between apps, so keys are matched case-insensitively. No response (back pressed) or an unknown status counts as failed.
UpiResult parseUpiResponse(String? raw) {
  final f = <String, String>{};
  for (final part in (raw ?? '').split('&')) {
    final i = part.indexOf('=');
    if (i <= 0) continue;
    var v = part.substring(i + 1);
    try {
      v = Uri.decodeComponent(v.replaceAll('+', ' '));
    } catch (_) {} // a malformed escape: keep it as sent
    f[part.substring(0, i).trim().toLowerCase()] = v.trim();
  }
  String? get(String k) => (f[k]?.isEmpty ?? true) ? null : f[k];
  // Pending only when the app clearly says so and gives a reference to follow it with: a cancelled payment can come back
  // as "SUBMITTED" with nothing, and that is not a payment.
  final hasRef = get('txnid') != null || (get('approvalrefno') ?? get('approvalref')) != null;
  final status = switch ((get('status') ?? '').toUpperCase()) {
    'SUCCESS' || 'SUCCESSFUL' => UpiStatus.success,
    'SUBMITTED' || 'PENDING' when hasRef => UpiStatus.pending,
    _ => UpiStatus.failed,
  };
  return UpiResult(status, txnId: get('txnid'), responseCode: get('responsecode'), approvalRef: get('approvalrefno') ?? get('approvalref'), txnRef: get('txnref'));
}

/// A UPI app on the phone.
class UpiApp {
  const UpiApp(this.packageName, this.label, this.icon);
  final String packageName, label;
  final Uint8List? icon;
}

/// The Android side (MainActivity): lists UPI apps and opens one with a payment link.
class UpiChannel {
  const UpiChannel();
  static const _ch = MethodChannel('infrasure/upi');

  Future<List<UpiApp>> apps() async {
    final list = await _ch.invokeListMethod<Map<Object?, Object?>>('listUpiApps') ?? const [];
    return [for (final m in list) UpiApp(m['package']! as String, m['label']! as String, m['icon'] as Uint8List?)];
  }

  /// Opens [app] with [uri]; completes with its raw response when the user comes back (null if none).
  Future<String?> pay(UpiApp app, String uri) => _ch.invokeMethod<String>('startPayment', {'package': app.packageName, 'uri': uri});
}

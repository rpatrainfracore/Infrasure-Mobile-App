import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../core/network/client_api_client.dart';
import '../payments/upi.dart';
import 'auth.dart';
import 'client.dart';
import 'helpdesk.dart' show ticketDateTime;
import 'module_data.dart';
import 'store.dart';

/// "₹1,250" or "₹1,250.50", with Indian grouping (₹1,25,000).
String rupees(double amount) {
  final paise = (amount * 100).round();
  final whole = (paise ~/ 100).toString(), cents = paise % 100;
  final head = whole.length > 3 ? whole.substring(0, whole.length - 3) : '', tail = whole.length > 3 ? whole.substring(whole.length - 3) : whole;
  final grouped = [for (var i = head.length; i > 0; i -= 2) head.substring(i - 2 < 0 ? 0 : i - 2, i)].reversed.join(',');
  return '₹${grouped.isEmpty ? '' : '$grouped,'}$tail${cents == 0 ? '' : '.${cents.toString().padLeft(2, '0')}'}';
}

/// How and when a bill was paid. [confirmed] is false while the bank or UPI app has only said "submitted".
class BillPayment {
  const BillPayment({required this.paidAt, required this.method, required this.reference, this.bankRef, this.confirmed = true, this.receiptId, this.receiptNo, this.bank, this.paidBy});
  final DateTime paidAt;

  /// What it went through: a UPI app's name ("Google Pay"), "Visa •• 1111", "HDFC Bank", "Cash".
  final String method, reference;
  final String? bankRef;
  final bool confirmed;

  /// The society's own receipt for it: the id that opens it, its number, the bank on it, and who paid.
  final String? receiptId, receiptNo, bank, paidBy;
}

/// One bill: a month's maintenance, or one charge of the society (a lift, parking).
class Bill {
  const Bill({required this.id, required this.month, required this.amount, this.dueDate, this.payment, this.group});
  final String id, month;
  final double amount;

  /// What the charge belongs to ("Monthly Maintenance", "Society Charges"), when the society's server says.
  final String? group;

  /// A day, no time.
  final DateTime? dueDate;
  final BillPayment? payment;

  /// "April · Monthly Maintenance"; just the month for a bill with no group.
  String get label => group == null ? month : '$month · $group';

  bool get isPaid => payment?.confirmed ?? false;

  /// Paid, and waiting for the bank to confirm: it stays under Pending and cannot be paid twice.
  bool get isProcessing => payment != null && !payment!.confirmed;

  /// Past its due day and still to pay.
  bool overdue(DateTime now) => payment == null && dueDate != null && dueDate!.isBefore(DateTime(now.year, now.month, now.day));

  Bill paidWith(BillPayment p) => Bill(id: id, month: month, amount: amount, dueDate: dueDate, payment: p, group: group);
}

/// The text a resident shares as a receipt.
String receiptText(Bill b, String society) {
  final p = b.payment!;
  return [
    'Payment receipt — $society',
    'Bill: ${b.label}',
    'Amount: ${rupees(b.amount)}',
    'Paid on: ${ticketDateTime(p.paidAt)}',
    'Paid via: ${p.method}',
    if (p.reference.isNotEmpty) 'Reference: ${p.reference}',
    if (p.receiptNo != null) 'Receipt no: ${p.receiptNo}',
    if (p.bank != null) 'Bank: ${p.bank}',
    if (p.bankRef != null) 'Bank reference: ${p.bankRef}',
  ].join('\n');
}

/// What the society's server gives for a receipt: its details, or the receipt itself as a file (a PDF).
sealed class ReceiptAnswer {
  const ReceiptAnswer();
}

class ReceiptFacts extends ReceiptAnswer {
  const ReceiptFacts(this.facts);
  final List<Fact> facts;
}

class ReceiptFile extends ReceiptAnswer {
  const ReceiptFile(this.bytes, this.mime, this.name);
  final List<int> bytes;
  final String mime, name;
}

abstract class MaintenanceRepository {
  /// The resident's bills, paid and pending.
  Future<List<Bill>> list(ClientConfig c, SessionContext? x);

  /// Tells the server a payment was made, so it can verify it and mark the bill.
  Future<void> record(ClientConfig c, SessionContext? x, Bill bill, BillPayment payment);

  /// The society's receipt for [receiptId]. Throws when it cannot be had.
  Future<ReceiptAnswer> receipt(ClientConfig c, SessionContext? x, String receiptId);
}

/// The society's own server, as the signed-in resident ([ServerApi]: user token, building and year on every call).
/// Checked on the real server: it answers the same with or without the building and year.
// TODO(backend): there is no path yet to tell the server that a payment was made (record does nothing), and the receipt
// path answered 500 ("Unable to load this screen") on the test server, so what it sends (JSON or a PDF) is unseen: both
// are handled by their content type.
class HttpMaintenanceRepository implements MaintenanceRepository {
  HttpMaintenanceRepository(ClientStore store, {required Future<Session> Function(ClientConfig c, Session s) refresh, HttpClientAdapter? adapter}) : _api = ServerApi(store, refresh: refresh, adapter: adapter);
  final ServerApi _api;

  static const billsPath = '/api/mobile-app/my-maintenance', receiptPath = '/api/mobile-app/my-maintenance/receipt';

  @override
  Future<List<Bill>> list(ClientConfig c, SessionContext? x) async => parseBills((await _api.dio(c).get<Object?>(billsPath)).data);

  @override
  Future<void> record(ClientConfig c, SessionContext? x, Bill bill, BillPayment payment) async {}

  @override
  Future<ReceiptAnswer> receipt(ClientConfig c, SessionContext? x, String receiptId) async {
    final r = await _api.dio(c).get<List<int>>('$receiptPath/${Uri.encodeComponent(receiptId)}', options: Options(responseType: ResponseType.bytes, headers: {'Accept': 'application/json, application/pdf, */*'}));
    return parseReceipt(r.data ?? const [], r.headers.value('content-type'), 'receipt-$receiptId');
  }
}

/// What a receipt answer holds: a file (a PDF, or any type that is no JSON or text) or JSON, whose plain fields become
/// the receipt's details. Throws [FormatException] for JSON that says no or has nothing.
ReceiptAnswer parseReceipt(List<int> bytes, String? contentType, String name) {
  final type = (contentType ?? '').split(';').first.trim().toLowerCase();
  final pdf = bytes.length > 4 && String.fromCharCodes(bytes.take(4)) == '%PDF';
  if (pdf || type == 'application/pdf' || type.startsWith('image/') || type == 'application/octet-stream') {
    if (bytes.isEmpty) throw const FormatException('empty file');
    return ReceiptFile(bytes, pdf ? 'application/pdf' : (type.isEmpty ? 'application/octet-stream' : type), pdf || type == 'application/pdf' ? '$name.pdf' : name);
  }
  final d = answerData(utf8.decode(bytes));
  final out = <Fact>[];
  void add(String key, Object? v) {
    if (v == null || v is List) return;
    final k = key.toLowerCase();
    if (k.contains('url') || k.contains('token') || k.contains('path')) return;
    if (v is Map) {
      for (final e in v.entries) {
        if (e.value is! Map) add('${e.key}', e.value);
      }
      return;
    }
    final t = '$v'.trim();
    if (t.isNotEmpty && t != 'null') out.add((_humanise(key), t));
  }

  if (d is Map) {
    for (final e in d.entries) {
      add('${e.key}', e.value);
    }
  }
  if (out.isEmpty) throw const FormatException('no receipt');
  return ReceiptFacts(out);
}

/// "receiptNumber" and "paid_by" read "Receipt number" and "Paid by".
String _humanise(String key) {
  final words = key.replaceAllMapped(RegExp(r'([a-z0-9])([A-Z])'), (m) => '${m[1]} ${m[2]}').replaceAll('_', ' ').trim().toLowerCase();
  return words.isEmpty ? key : words[0].toUpperCase() + words.substring(1);
}

/// The bills in a my-maintenance answer: every charge the society bills (grouped as "Monthly Maintenance", "Society Charges"
/// and so on) has items; what is still owed on an item is one pending bill, and each payment on it is one paid bill (with
/// its receipt). Throws [FormatException] when the answer says no or is not this shape.
List<Bill> parseBills(Object? body) {
  final d = answerFields(body);
  final out = <Bill>[];
  for (final g in d.rows('groups')) {
    final group = g.str('name');
    for (final it in g.rows('items')) {
      final id = it.str('id'), name = it.str('name');
      if (id == null || name == null) continue;
      final due = _day(it.when('dueDate') ?? _shortDate(it.str('dueDate')));
      final pending = it.number('pending') ?? 0;
      if (pending > 0) out.add(Bill(id: 'i$id', month: name, amount: pending, dueDate: due, group: group));
      final pays = it.rows('payments');
      for (final p in pays) {
        final amount = p.number('amount');
        final at = p.when('paidDate') ?? _shortDate(p.str('paidDate'));
        if (amount == null || amount <= 0 || at == null) continue;
        final receipt = p.str('receiptId');
        out.add(Bill(
          id: 'i$id-${receipt ?? out.length}',
          month: name,
          amount: amount,
          dueDate: due,
          group: group,
          payment: BillPayment(
            paidAt: at,
            method: p.str('paymentMode') ?? 'Payment',
            reference: p.str('referenceNumber') ?? '',
            receiptId: receipt,
            receiptNo: p.str('receiptNumber'),
            bank: p.str('bankName'),
            paidBy: p.str('paidBy'),
          ),
        ));
      }
      // shortcut: money paid with no payment record on it (the server sends none yet) is not listed; it only lowers what is owed.
    }
  }
  return out;
}

DateTime? _day(DateTime? d) => d == null ? null : DateTime(d.year, d.month, d.day);

const _mon = {'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6, 'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12};

/// "05 Apr 2026", the way the maintenance answer writes its dates.
DateTime? _shortDate(String? s) {
  final m = RegExp(r'^(\d{1,2})\s+([A-Za-z]{3})[a-z]*\s+(\d{4})$').firstMatch(s?.trim() ?? '');
  final mo = m == null ? null : _mon[m[2]!.toLowerCase()];
  return m == null || mo == null ? null : DateTime(int.parse(m[3]!), mo, int.parse(m[1]!));
}

/// Where a society takes UPI payments: its merchant UPI ID and the name the resident's UPI app shows.
class PaymentConfig {
  const PaymentConfig({this.upiId, this.payeeName});
  final String? upiId, payeeName;

  /// UPI can be offered only with a UPI ID that looks like one: never a made-up one.
  bool get upiReady => upiId != null && vpaError(upiId!) == null;
}

abstract class PaymentConfigRepository {
  /// The society's payment settings for this building (the server may keep them per society or per building).
  Future<PaymentConfig> fetch(ClientConfig c, SessionContext? x);
}

/// A society with nothing set up: UPI is off, card and net banking still work.
class UnsetPaymentConfig implements PaymentConfigRepository {
  const UnsetPaymentConfig();
  @override
  Future<PaymentConfig> fetch(ClientConfig c, SessionContext? x) async => const PaymentConfig();
}

/// The society's own server. Not in use yet: main.dart runs on [UnsetPaymentConfig] until this endpoint exists.
// TODO(backend): agree the path and the answer with the society ERP team. Assumed: GET with clientId (and the building
// and year, which the client adds) answering {data: {upi_id, payee_name}}.
class HttpPaymentConfigRepository implements PaymentConfigRepository {
  HttpPaymentConfigRepository(this.store, {required this.refresh, this.adapter});
  final ClientStore store;
  final HttpClientAdapter? adapter;
  final Future<Session> Function(ClientConfig c, Session s) refresh;
  final _apis = <String, ClientApiClient>{};

  static const path = '/api/TODO/payment-config';

  @override
  Future<PaymentConfig> fetch(ClientConfig c, SessionContext? x) async {
    final api = _apis.putIfAbsent('${c.clientId} ${c.baseUrl}', () => ClientApiClient(c, store, adapter: adapter, refresh: (s) => refresh(c, s)));
    final j = (await api.dio.get<Object?>(path, queryParameters: {'clientId': c.clientId})).data;
    final m = j is String ? jsonDecode(j) : j;
    if (m is! Map || m['status'] == false || m['data'] is! Map) throw const FormatException('no payment config');
    final d = m['data'] as Map;
    String? str(Object? v) => v == null || '$v'.trim().isEmpty ? null : '$v'.trim();
    return PaymentConfig(upiId: str(d['upi_id']), payeeName: str(d['payee_name']));
  }
}

/// A test UPI ID for a debug or profile build, from `--dart-define=DEBUG_UPI_ID=…`. A release build never has one: this
/// is not even compiled into it, and with none given the society's setting stands.
PaymentConfigRepository debugPaymentConfig({bool release = kReleaseMode, String id = const String.fromEnvironment('DEBUG_UPI_ID'), String name = const String.fromEnvironment('DEBUG_UPI_NAME')}) {
  if (release || id.isEmpty) return const UnsetPaymentConfig();
  return _Fixed(PaymentConfig(upiId: id, payeeName: name.isEmpty ? null : name));
}

class _Fixed implements PaymentConfigRepository {
  const _Fixed(this.config);
  final PaymentConfig config;
  @override
  Future<PaymentConfig> fetch(ClientConfig c, SessionContext? x) async => config;
}

/// The bills and payment settings of the signed-in resident. They belong to one society, building and year: a change of
/// any of them (or signing out) drops what is held.
class MaintenanceController extends ChangeNotifier {
  MaintenanceController(this.repo, this.configRepo, this._client, this._context);
  final MaintenanceRepository repo;
  final PaymentConfigRepository configRepo;
  final ClientConfig? Function() _client;
  final SessionContext? Function() _context;

  /// Null until the first load.
  List<Bill>? bills;
  bool loading = false;
  String? err;
  PaymentConfig? config;

  int _era = 0;
  bool _disposed = false;

  List<Bill> get pending => [...?bills?.where((b) => !b.isPaid)];
  List<Bill> get paid => [...?bills?.where((b) => b.isPaid)];

  /// What is still to pay, bills waiting for a bank's confirmation included.
  double get totalDue => pending.fold(0.0, (t, b) => t + b.amount);

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void reset() {
    _era++;
    bills = null;
    err = null;
    loading = false;
    config = null;
    notifyListeners();
  }

  Future<void> load({bool refresh = false}) async {
    final c = _client();
    if (c == null || loading || (bills != null && !refresh)) return;
    final era = _era;
    loading = true;
    err = null;
    notifyListeners();
    try {
      final list = await repo.list(c, _context());
      if (era == _era) bills = list;
    } catch (e) {
      debugPrint('Bills not loaded: ${e.runtimeType}');
      if (era == _era) err = 'We couldn’t load your bills';
    } finally {
      if (era == _era) {
        loading = false;
        notifyListeners();
      }
    }
    loadConfig().ignore();
  }

  /// The society's payment settings; a failure means UPI is not offered (card and net banking still are).
  Future<void> loadConfig() async {
    final c = _client();
    if (c == null || config != null) return;
    final era = _era;
    try {
      final cfg = await configRepo.fetch(c, _context());
      if (era != _era) return;
      config = cfg;
    } catch (e) {
      debugPrint('Payment settings not loaded: ${e.runtimeType}');
      if (era == _era) config = const PaymentConfig();
    }
    notifyListeners();
  }

  /// The society's receipt for a paid [bill] (one that came from the server has an id to ask with).
  Future<ReceiptAnswer> receipt(Bill bill) {
    final id = bill.payment?.receiptId, c = _client();
    if (id == null || c == null) throw StateError('no receipt to ask for');
    return repo.receipt(c, _context(), id);
  }

  /// [bill] was paid (or is waiting for confirmation): it moves, and the server is told.
  void markPaid(Bill bill, BillPayment p) {
    final list = bills;
    final c = _client();
    if (list == null) return;
    bills = [for (final b in list) b.id == bill.id ? b.paidWith(p) : b];
    notifyListeners();
    if (c != null) repo.record(c, _context(), bill, p).catchError((Object e) => debugPrint('Payment not recorded: ${e.runtimeType}')).ignore();
  }
}

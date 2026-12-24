import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../core/network/client_api_client.dart';
import '../payments/upi.dart';
import 'auth.dart';
import 'client.dart';
import 'helpdesk.dart' show ticketDateTime;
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
  const BillPayment({required this.paidAt, required this.method, required this.reference, this.bankRef, this.confirmed = true});
  final DateTime paidAt;

  /// What it went through: a UPI app's name ("Google Pay"), "Visa •• 1111", "HDFC Bank".
  final String method, reference;
  final String? bankRef;
  final bool confirmed;
}

/// One month's maintenance bill.
class Bill {
  const Bill({required this.id, required this.month, required this.amount, this.dueDate, this.payment});
  final String id, month;
  final double amount;

  /// A day, no time.
  final DateTime? dueDate;
  final BillPayment? payment;

  bool get isPaid => payment?.confirmed ?? false;

  /// Paid, and waiting for the bank to confirm: it stays under Pending and cannot be paid twice.
  bool get isProcessing => payment != null && !payment!.confirmed;

  /// Past its due day and still to pay.
  bool overdue(DateTime now) => payment == null && dueDate != null && dueDate!.isBefore(DateTime(now.year, now.month, now.day));

  Bill paidWith(BillPayment p) => Bill(id: id, month: month, amount: amount, dueDate: dueDate, payment: p);
}

/// The text a resident shares as a receipt.
String receiptText(Bill b, String society) {
  final p = b.payment!;
  return [
    'Payment receipt — $society',
    'Bill: ${b.month}',
    'Amount: ${rupees(b.amount)}',
    'Paid on: ${ticketDateTime(p.paidAt)}',
    'Paid via: ${p.method}',
    'Reference: ${p.reference}',
    if (p.bankRef != null) 'Bank reference: ${p.bankRef}',
  ].join('\n');
}

abstract class MaintenanceRepository {
  /// The resident's bills, paid and pending.
  Future<List<Bill>> list(ClientConfig c, SessionContext? x);

  /// Tells the server a payment was made, so it can verify it and mark the bill.
  Future<void> record(ClientConfig c, SessionContext? x, Bill bill, BillPayment payment);
}

/// The society's own server, as the signed-in resident ([ClientApiClient]: user token, building and year on every call).
/// Not in use yet: the app runs on its demo bills until the paths below exist.
// TODO(backend): agree the paths, parameters and answers with the society ERP team, then use this in main.dart. Assumed:
// GET list    {data: {bills: [{id, month, amount, due_date, paid_at, method, reference, bank_reference, status}]}}
// POST record {bill_id, method, reference, bank_reference, status} — the server must verify the payment itself (gateway
//             callback / bank) before it marks the bill paid; a UPI app saying SUCCESS is not proof.
class HttpMaintenanceRepository implements MaintenanceRepository {
  HttpMaintenanceRepository(this.store, {required this.refresh, this.adapter});
  final ClientStore store;
  final HttpClientAdapter? adapter;
  final Future<Session> Function(ClientConfig c, Session s) refresh;
  final _apis = <String, ClientApiClient>{};

  static const billsPath = '/api/TODO/maintenance/bills', recordPath = '/api/TODO/maintenance/payments';

  Dio _dio(ClientConfig c) => _apis.putIfAbsent('${c.clientId} ${c.baseUrl}', () => ClientApiClient(c, store, adapter: adapter, refresh: (s) => refresh(c, s))).dio;

  @override
  Future<List<Bill>> list(ClientConfig c, SessionContext? x) async => parseBills((await _dio(c).get<Object?>(billsPath, queryParameters: {'clientId': c.clientId})).data);

  @override
  Future<void> record(ClientConfig c, SessionContext? x, Bill bill, BillPayment p) async {
    await _dio(c).post<Object?>(recordPath, data: {
      'clientId': c.clientId,
      'bill_id': bill.id,
      'method': p.method,
      'reference': p.reference,
      'bank_reference': p.bankRef,
      'status': p.confirmed ? 'success' : 'pending',
    });
  }
}

/// The bills in a list answer. Throws [FormatException] when the answer says no or is not this shape; a row without an id,
/// a month or an amount is skipped.
List<Bill> parseBills(Object? body) {
  final j = body is String ? jsonDecode(body) : body;
  if (j is! Map || j['status'] == false || j['data'] is! Map || (j['data'] as Map)['bills'] is! List) throw const FormatException('no bills');
  String? str(Object? v) => v == null || '$v'.trim().isEmpty ? null : '$v'.trim();
  DateTime? day(Object? v) {
    final d = DateTime.tryParse(str(v) ?? '');
    return d == null ? null : DateTime(d.year, d.month, d.day);
  }

  return [
    for (final r in (j['data'] as Map)['bills'] as List)
      if (r is Map && str(r['id']) != null && str(r['month']) != null && num.tryParse('${r['amount']}') != null)
        Bill(
          id: str(r['id'])!,
          month: str(r['month'])!,
          amount: num.parse('${r['amount']}').toDouble(),
          dueDate: day(r['due_date']),
          payment: str(r['paid_at']) == null
              ? null
              : BillPayment(
                  paidAt: DateTime.tryParse(str(r['paid_at'])!)?.toLocal() ?? DateTime.now(),
                  method: str(r['method']) ?? '',
                  reference: str(r['reference']) ?? '',
                  bankRef: str(r['bank_reference']),
                  confirmed: (str(r['status']) ?? 'success').toLowerCase() != 'pending',
                ),
        ),
  ];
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

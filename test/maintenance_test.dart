import 'dart:async';
import 'dart:convert';

import 'package:community_app/app/app.dart';
import 'package:community_app/app/app_state.dart';
import 'package:community_app/app/routes.dart';
import 'package:community_app/payments/gateway.dart';
import 'package:community_app/tenant/auth.dart';
import 'package:community_app/tenant/client.dart';
import 'package:community_app/tenant/demo_resident.dart';
import 'package:community_app/tenant/maintenance.dart';
import 'package:community_app/tenant/store.dart';
import 'package:dio/dio.dart';
import 'package:community_app/tenant/settings.dart';
import 'package:community_app/tenant/tenants.dart';
import 'package:community_app/widgets/app_icon.dart';
import 'package:community_app/widgets/controls.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';
import 'nav.dart';
import 'tracking.dart';

const _society = ClientConfig(clientId: '7007', regNo: '7007', name: 'Zephyr Court Residents', baseUrl: 'https://test.infrasure-tech.com', projectId: '3');
const _upi = PaymentConfig(upiId: 'society@okaxis', payeeName: 'Zephyr Court Residents');

/// A text by what it says: the app joins a line's last words with a no-break space.
Finder _t(String text) => find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().replaceAll('\u00A0', ' ') == text);

final _today = DateTime.now();
DateTime _day(int plus) => DateTime(_today.year, _today.month, _today.day + plus);
Bill _open1(String id, String month, {int due = 10, double amount = 4250}) => Bill(id: id, month: month, amount: amount, dueDate: _day(due));
Bill _paid1(String id, String month, {String method = 'Google Pay', String ref = 'INF100'}) =>
    Bill(id: id, month: month, amount: 4250, dueDate: _day(-30), payment: BillPayment(paidAt: DateTime(2026, 12, 4, 9, 30), method: method, reference: ref, bankRef: '555'));

class _Repo implements MaintenanceRepository {
  _Repo(this.bills);
  List<Bill> bills;
  final recorded = <(String, String)>[];
  @override
  Future<List<Bill>> list(ClientConfig c, SessionContext? x) async => bills;
  @override
  Future<void> record(ClientConfig c, SessionContext? x, Bill bill, BillPayment p) async => recorded.add((bill.id, p.reference));
  final receiptsAsked = <String>[];
  Future<ReceiptAnswer> Function(String id) onReceipt = (id) async => throw StateError('no receipt');
  @override
  Future<ReceiptAnswer> receipt(ClientConfig c, SessionContext? x, String receiptId) {
    receiptsAsked.add(receiptId);
    return onReceipt(receiptId);
  }
}

class _Cfg implements PaymentConfigRepository {
  const _Cfg(this.config);
  final PaymentConfig config;
  @override
  Future<PaymentConfig> fetch(ClientConfig c, SessionContext? x) async => config;
}

/// A 360x800 phone, signed in, on the Maintenance screen.
Future<AppState> _screen(WidgetTester tester, {List<Bill>? bills, PaymentConfig config = const PaymentConfig(), _Repo? repo, void Function(String)? onShare, Future<void> Function(List<int>, String, String)? onShareFile, PaymentGateway? gateway}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  tester.view.padding = tester.view.viewPadding = const FakeViewPadding(top: 90);
  addTearDown(tester.view.reset);
  final s = AppState(
    tenants: MockTenantRepository(delay: Duration.zero, clients: const [_society]),
    settingsRepo: MockClientSettingsRepository(delay: Duration.zero),
    auth: MockAuthRepository(delay: Duration.zero),
    client: _society,
    session: MockAuthRepository.sessionFor(_society, 'demo'),
    maintenanceRepo: repo ?? _Repo(bills ?? [_open1('o', 'October 2023'), _paid1('s', 'September 2023'), _paid1('a', 'August 2023', method: 'Visa •• 1111', ref: 'pay_test_AB')]),
    paymentConfigRepo: _Cfg(config),
    share: (t) async => onShare?.call(t),
    shareFile: (b, n, m) async => onShareFile?.call(b, n, m),
    gateway: gateway,
  );
  await tester.pumpWidget(CommunityApp(state: s));
  s.endSplash();
  await settle(tester);
  await goTo(tester, Paths.maintenance);
  return s;
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 2));
}

/// The phone's UPI side, scripted: one app, whose payments answer [reply]; records the links it was given.
List<String> _upiApp(String reply) {
  final uris = <String>[];
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('infrasure/upi'), (call) async {
    if (call.method == 'listUpiApps') {
      return [
        {'package': 'com.phonepe.app', 'label': 'PhonePe'},
      ];
    }
    uris.add((call.arguments as Map)['uri'] as String);
    return reply;
  });
  addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('infrasure/upi'), null));
  return uris;
}

void main() {
  setUpAll(loadAppFont);

  group('model', () {
    test('rupees: Indian grouping, paise only when there are some', () {
      expect([for (final a in <double>[0, 99, 4250, 99999, 100000, 125000, 1234.5, 12345678]) rupees(a)], ['₹0', '₹99', '₹4,250', '₹99,999', '₹1,00,000', '₹1,25,000', '₹1,234.50', '₹1,23,45,678']);
    });

    test('a bill is overdue only after its due day, and only while unpaid', () {
      final now = DateTime(2026, 12, 24, 15);
      expect(Bill(id: '1', month: 'm', amount: 1, dueDate: DateTime(2026, 12, 23)).overdue(now), isTrue);
      expect(Bill(id: '1', month: 'm', amount: 1, dueDate: DateTime(2026, 12, 24)).overdue(now), isFalse); // due today
      expect(Bill(id: '1', month: 'm', amount: 1).overdue(now), isFalse);
      expect(_paid1('1', 'm').copyDue(DateTime(2020)).overdue(now), isFalse);
    });

    test('bills from the server (its real shape): what is owed on an item is a pending bill, each payment a paid one with its receipt', () {
      final list = parseBills({
        'status': true,
        'data': {
          'groups': [
            {
              'id': '101',
              'name': 'Monthly Maintenance',
              'items': [
                {'id': 1, 'name': 'April', 'amount': 4000, 'paid': 4000, 'pending': 0, 'startDate': '01 Apr 2026', 'dueDate': '10 Apr 2026', 'status': 'Paid', 'payments': [{'receiptId': 77, 'receiptNumber': 5001, 'paidDate': '05 Apr 2026', 'amount': 4000, 'paymentMode': 'Cash', 'referenceNumber': '-', 'bankName': '—', 'paidBy': 'Pat Resident', 'printUrl': 'https://secret.test/print'}]},
                {'id': 2, 'name': 'May', 'amount': '4,000.00', 'paid': 0, 'pending': '4000', 'dueDate': '10 May 2026', 'status': 'Pending', 'payments': []},
                {'id': 3, 'name': 'June', 'amount': 4000, 'paid': 1500, 'pending': 2500, 'dueDate': '2026-06-10', 'payments': [{'receiptId': 78, 'paidDate': '2026-06-02', 'amount': 1500, 'paymentMode': 'UPI', 'referenceNumber': 'REF9', 'bankName': 'Test Bank'}]},
                {'name': 'no id', 'amount': 1},
                {'id': 9, 'amount': 1},
              ],
            },
            {
              'id': '102',
              'name': 'Society Charges',
              'items': [
                {'id': 4, 'name': 'Lift Maintenance', 'amount': 500, 'paid': 0, 'pending': 500, 'dueDate': null, 'payments': null},
              ],
            },
          ],
        },
      });
      expect([for (final b in list) (b.id, b.label, b.amount, b.isPaid)], [
        ('i1-77', 'April · Monthly Maintenance', 4000.0, true),
        ('i2', 'May · Monthly Maintenance', 4000.0, false),
        ('i3', 'June · Monthly Maintenance', 2500.0, false), // what is still owed
        ('i3-78', 'June · Monthly Maintenance', 1500.0, true), // and what was paid
        ('i4', 'Lift Maintenance · Society Charges', 500.0, false),
      ]);
      expect(list[1].dueDate, DateTime(2026, 5, 10));
      expect(list[2].dueDate, DateTime(2026, 6, 10)); // a date in ISO form too
      expect(list.last.dueDate, isNull);
      final p = list.first.payment!;
      expect((p.paidAt, p.method, p.reference, p.receiptId, p.receiptNo, p.paidBy, p.bank), (DateTime(2026, 4, 5), 'Cash', '', '77', '5001', 'Pat Resident', null));
      expect(list[3].payment!.reference, 'REF9');
      expect(list[3].payment!.bank, 'Test Bank');
      expect(parseBills({'status': true, 'data': {'groups': []}}), isEmpty);
      expect(() => parseBills({'status': false}), throwsFormatException);
      expect(() => parseBills('nope'), throwsA(anything));
    });

    test('a receipt answer: JSON details (links and files left out), or a file by its type', () {
      final facts = parseReceipt(utf8.encode(jsonEncode({'status': true, 'data': {'receiptNumber': 5001, 'paid_by': 'Pat', 'amount': '4,000', 'printUrl': 'https://secret.test/x', 'file_path': '/a/b', 'note': null, 'lines': [1], 'society': {'name': 'Test Society'}}})), 'application/json; charset=utf-8', 'receipt-1') as ReceiptFacts;
      expect(facts.facts, [('Receipt number', '5001'), ('Paid by', 'Pat'), ('Amount', '4,000'), ('Name', 'Test Society')]);
      final pdf = parseReceipt([0x25, 0x50, 0x44, 0x46, 0x2d, 1, 2], 'application/json', 'receipt-1') as ReceiptFile; // the bytes say PDF whatever the header says
      expect((pdf.mime, pdf.name, pdf.bytes.length), ('application/pdf', 'receipt-1.pdf', 7));
      final img = parseReceipt([1, 2, 3], 'image/png', 'receipt-2') as ReceiptFile;
      expect((img.mime, img.name), ('image/png', 'receipt-2'));
      expect(() => parseReceipt(const [], 'application/pdf', 'r'), throwsFormatException);
      expect(() => parseReceipt(utf8.encode('{"status":false}'), 'application/json', 'r'), throwsFormatException);
      expect(() => parseReceipt(utf8.encode('{"status":true,"data":{}}'), 'application/json', 'r'), throwsFormatException);
      expect(() => parseReceipt(utf8.encode('<html>'), 'text/html', 'r'), throwsA(anything));
    });

    test('the server: GET my-maintenance and my-maintenance/receipt/{id} as the resident, never with the app\'s token', () async {
      final store = ClientStore(MemoryStore());
      await store.saveSession(_society, Session(accessToken: 'user-tok', expiresAt: DateTime(2100), context: const SessionContext(userId: '7', username: 'u', buildingId: '1003', financialYearId: '12')));
      final http = FakeHttp((o) async => o.path.contains('/receipt/')
          ? ResponseBody.fromBytes([0x25, 0x50, 0x44, 0x46, 0x2d, 1], 200, headers: {Headers.contentTypeHeader: ['application/pdf']})
          : jsonResponse(200, {'status': true, 'data': {'groups': []}}));
      final repo = HttpMaintenanceRepository(store, refresh: (c, s) async => s, adapter: http);
      expect(await repo.list(_society, null), isEmpty);
      final r = await repo.receipt(_society, null, '77/8');
      expect(r, isA<ReceiptFile>());
      expect(http.seen.map((o) => (o.method, o.path)), [('GET', '/api/mobile-app/my-maintenance'), ('GET', '/api/mobile-app/my-maintenance/receipt/77%2F8')]);
      for (final o in http.seen) {
        expect(o.headers['Authorization'], 'Bearer user-tok');
        expect(o.queryParameters, {'building_id': '1003', 'financial_year_id': '12'});
      }
      final bad = HttpMaintenanceRepository(store, refresh: (c, s) async => s, adapter: FakeHttp((o) async => jsonResponse(500, {'status': false, 'message': 'Unable to load this screen'})));
      await expectLater(bad.receipt(_society, null, '77'), throwsA(anything));
      await expectLater(bad.list(_society, null), throwsA(anything));
      await repo.record(_society, null, _open1('o', 'May'), BillPayment(paidAt: DateTime(2026), method: 'x', reference: 'y')); // nothing to tell yet: does nothing
      expect(http.seen.length, 2);
    });

    test('UPI is offered only with a UPI ID that looks like one; a release build never takes the debug one', () async {
      expect(const PaymentConfig().upiReady, isFalse);
      expect(const PaymentConfig(upiId: 'not a vpa').upiReady, isFalse);
      expect(_upi.upiReady, isTrue);
      expect((await debugPaymentConfig(release: false).fetch(_society, null)).upiReady, isFalse); // nothing given: nothing set
      expect((await debugPaymentConfig(release: false, id: 'debug.test@invalid').fetch(_society, null)).upiId, 'debug.test@invalid');
      expect((await debugPaymentConfig(release: true, id: 'debug.test@invalid').fetch(_society, null)).upiId, isNull);
    });

    test('the society\'s UPI comes from the ERP client answer: its ID, its payee name or else the society\'s name', () async {
      ClientConfig erp(Map<String, Object?> extra) => ClientConfig.fromErp({'client_id': '7007', 'client_name': 'Zephyr Court Residents', 'client_url': 'https://test.infrasure-tech.com', ...extra}, regNo: '7007');
      expect(erp({'upi_id': ' society@okhdfc '}).upiId, 'society@okhdfc');
      expect(erp({'upi_id': 12345}).upiId, '12345'); // any type reads: the check below refuses it
      expect(erp({}).upiId, isNull);
      expect(erp({'upi_id': '  '}).upiId, isNull);
      const repo = ClientPaymentConfig();
      var cfg = await repo.fetch(erp({'upi_id': 'society@okhdfc'}), null);
      expect((cfg.upiReady, cfg.upiId, cfg.payeeName), (true, 'society@okhdfc', 'Zephyr Court Residents'));
      cfg = await repo.fetch(erp({'upi_id': 'society@okhdfc', 'payee_name': 'Zephyr RWA'}), null);
      expect(cfg.payeeName, 'Zephyr RWA');
      for (final bad in <Object?>[null, '', 'no at sign', '12345', '9876543210', 'a@b', 'x y@okaxis', 'society@']) {
        expect((await repo.fetch(erp({'upi_id': bad}), null)).upiReady, isFalse, reason: '$bad');
      }
      // A bad or missing ID falls back to the debug test ID if there is one, and to nothing otherwise.
      final withDebug = ClientPaymentConfig(debugPaymentConfig(release: false, id: 'debug.test@invalid'));
      expect((await withDebug.fetch(erp({'upi_id': 'nope'}), null)).upiId, 'debug.test@invalid');
      expect((await withDebug.fetch(erp({'upi_id': 'society@okhdfc'}), null)).upiId, 'society@okhdfc'); // the society's own wins
      // A build with a test ID asks for it first; a release build has none, so the society's stands.
      final first = ClientPaymentConfig(debugPaymentConfig(release: false, id: 'debug.test@invalid'), true);
      expect((await first.fetch(erp({'upi_id': 'society@okhdfc'}), null)).upiId, 'debug.test@invalid');
      final release = ClientPaymentConfig(debugPaymentConfig(release: true, id: 'debug.test@invalid'), true);
      expect((await release.fetch(erp({'upi_id': 'society@okhdfc'}), null)).upiId, 'society@okhdfc');
    });

    test('the ERP\'s upi_mcc: read, kept with the society, passed on only when it is four digits', () async {
      ClientConfig erp(Map<String, Object?> extra) => ClientConfig.fromErp({'client_id': '7007', 'client_name': 'Zephyr Court Residents', 'client_url': 'https://test.infrasure-tech.com', 'upi_id': 'society@okhdfc', ...extra}, regNo: '7007');
      expect(erp({'upi_mcc': ' 8641 '}).upiMcc, '8641');
      expect(erp({}).upiMcc, isNull);
      expect(ClientConfig.fromJson(erp({'upi_mcc': '8641'}).toJson()).upiMcc, '8641');
      expect(ClientConfig.fromJson(erp({'upi_mcc': '8641'}).withLogoFile(null).toJson()).upiMcc, '8641');
      const repo = ClientPaymentConfig();
      expect((await repo.fetch(erp({'upi_mcc': '8641'}), null)).merchantCode, '8641');
      expect((await repo.fetch(erp({'upi_mcc': 864}), null)).merchantCode, isNull);
      expect((await repo.fetch(erp({}), null)).merchantCode, isNull);
    });

    test('the attempts (tr) stay after sign-out and go when the society is forgotten; an unreadable save counts as none', () async {
      final mem = MemoryStore();
      final st = ClientStore(mem);
      await st.saveUpiAttempt(_society, 'b1', {'tr': 'INF1', 'result': 'started', 'amount': 5.0});
      await st.saveUpiAttempt(_society, 'b1', {'tr': 'INF1', 'result': 'success'});
      await st.saveUpiAttempt(_society, 'b1', {'tr': 'INF2'});
      expect([for (final a in (await st.upiAttempts(_society))['b1']!) (a['tr'], a['result'], a['amount'])], [('INF1', 'success', 5.0), ('INF2', null, null)]);
      await st.signOut(_society);
      expect((await st.upiAttempts(_society)).keys, ['b1']);
      await st.forget(_society);
      expect(await st.upiAttempts(_society), isEmpty);
      await mem.write('upiref.7007', 'not json');
      expect(await st.upiAttempts(_society), isEmpty);
    });

    test('the UPI ID and payee name are kept with the saved society', () {
      const c = ClientConfig(clientId: '7007', regNo: '7007', name: 'Zephyr Court Residents', baseUrl: 'https://test.infrasure-tech.com', upiId: 'society@okhdfc', payeeName: 'Zephyr RWA');
      final back = ClientConfig.fromJson(c.toJson());
      expect((back.upiId, back.payeeName), ('society@okhdfc', 'Zephyr RWA'));
      expect((c.withLogoFile('x').upiId, c.withMobileToken('t').payeeName), ('society@okhdfc', 'Zephyr RWA'));
      expect(ClientConfig.fromJson({...c.toJson()}..remove('upiId')).upiId, isNull); // an older save has none
    });
  });

  group('controller', () {
    MaintenanceController make(_Repo r, {PaymentConfig cfg = const PaymentConfig()}) => MaintenanceController(r, _Cfg(cfg), () => _society, () => null);

    test('loads once, splits Pending and Paid, totals what is due', () async {
      final r = _Repo([_open1('1', 'October 2023'), _open1('2', 'November 2023', amount: 100), _paid1('3', 'September 2023')]);
      final m = make(r);
      expect(m.bills, isNull);
      await m.load();
      expect((m.pending.length, m.paid.length, m.totalDue), (2, 1, 4350));
      r.bills = [];
      await m.load(); // already loaded
      expect(m.bills!.length, 3);
      await m.load(refresh: true);
      expect(m.bills, isEmpty);
    });

    test('paying moves the bill to Paid, tells the server, and a bill awaiting the bank stays Pending', () async {
      final r = _Repo([_open1('1', 'October 2023'), _open1('2', 'November 2023')]);
      final m = make(r);
      await m.load();
      var notified = 0;
      m.addListener(() => notified++);
      m.markPaid(m.bills![0], BillPayment(paidAt: DateTime.now(), method: 'PhonePe', reference: 'R1'));
      expect([for (final b in m.pending) b.id], ['2']);
      expect([for (final b in m.paid) b.id], ['1']);
      m.markPaid(m.bills![1], BillPayment(paidAt: DateTime.now(), method: 'PhonePe', reference: 'R2', confirmed: false));
      expect((m.pending.single.isProcessing, m.totalDue, notified), (true, 4250, 2));
      await Future<void>.delayed(Duration.zero);
      expect(r.recorded, [('1', 'R1'), ('2', 'R2')]);
    });

    test('a reset (sign out, another year) drops the bills, and an answer that was still coming is ignored', () async {
      final slow = Completer<List<Bill>>();
      final m = MaintenanceController(_SlowRepo(slow.future), const _Cfg(_upi), () => _society, () => null);
      final loading = m.load();
      m.reset();
      slow.complete([_open1('1', 'October 2023')]);
      await loading;
      expect(m.bills, isNull);
      expect(m.config, isNull);
    });

    test('the society answering again with another UPI ID is read again; a reset (sign out, another society) clears it', () async {
      var society = const ClientConfig(clientId: '7007', regNo: '7007', name: 'Zephyr Court Residents', baseUrl: 'https://test.infrasure-tech.com', upiId: 'old@okhdfc');
      final m = MaintenanceController(_Repo([]), const ClientPaymentConfig(), () => society, () => null);
      await m.loadConfig();
      expect(m.config!.upiId, 'old@okhdfc');
      society = const ClientConfig(clientId: '7007', regNo: '7007', name: 'Zephyr Court Residents', baseUrl: 'https://test.infrasure-tech.com', upiId: 'new@okhdfc');
      m.reloadConfig();
      await Future<void>.delayed(Duration.zero);
      expect(m.config!.upiId, 'new@okhdfc');
      m.reset();
      expect(m.config, isNull);
    });

    test('settings that cannot be fetched leave UPI off', () async {
      final m = MaintenanceController(_Repo([]), _Boom(), () => _society, () => null);
      await m.loadConfig();
      expect(m.config!.upiReady, isFalse);
    });
  });

  testWidgets('Pending | Paid: counts on the switch, the total and a Pay on each pending bill; Paid lists receipts', (tester) async {
    final s = await _screen(tester);
    expect(_t('Pending (1)'), findsOneWidget);
    expect(_t('Paid (2)'), findsOneWidget);
    expect(_t('TOTAL DUE'), findsOneWidget);
    expect(_t('₹4,250'), findsNWidgets(2)); // the total and the bill
    expect(_t('October 2023'), findsOneWidget);
    expect(_t('Overdue'), findsNothing);
    expect(find.widgetWithText(PrimaryBtn, 'Pay'), findsOneWidget);
    expect(_t('September 2023'), findsNothing);
    await tester.tap(_t('Paid (2)'));
    await settle(tester);
    expect(_t('September 2023'), findsOneWidget);
    expect(find.textContaining('Google Pay'), findsOneWidget);
    expect(find.textContaining('Visa •• 1111'), findsOneWidget);
    expect(_t('Ref INF100'), findsOneWidget);
    expect(_t('View receipt'), findsNWidgets(2));
    expect(_t('Pay'), findsNothing);
    expect(_t('TOTAL DUE'), findsNothing);
    expect(s.maintenance.pending.length, 1);
    expect(tester.takeException(), isNull);
    await _close(tester);
  });

  testWidgets('an overdue bill says so in red; the demo bills have one open and two paid', (tester) async {
    await _screen(tester, bills: [_open1('1', 'October 2023', due: -3)]);
    expect(find.textContaining('Overdue'), findsWidgets);
    expect(find.textContaining('· Overdue'), findsOneWidget);
    await _close(tester);
    final demo = DemoResidentData.bills(DateTime.now());
    expect([for (final b in demo) b.isPaid], [false, true, true]);
    expect(demo.first.overdue(DateTime.now()), isFalse);
  });

  testWidgets('nothing pending: "All clear", and no total', (tester) async {
    await _screen(tester, bills: [_paid1('1', 'September 2023')]);
    expect(_t('Pending (0)'), findsOneWidget);
    expect(_t('All clear 🎉'), findsOneWidget);
    expect(_t('Nothing to pay'), findsOneWidget);
    expect(_t('TOTAL DUE'), findsNothing);
    await _close(tester);
  });

  testWidgets('View receipt: the society, the amount, when, how and the references; Share hands the text to the phone', (tester) async {
    String? shared;
    await _screen(tester, onShare: (t) => shared = t);
    await tester.tap(_t('Paid (2)'));
    await settle(tester);
    await tester.tap(_t('View receipt').first);
    await settle(tester);
    expect(_t('Zephyr Court Residents'), findsOneWidget);
    expect(_t('Payment receipt'), findsOneWidget);
    for (final t in ['September 2023', '₹4,250', 'Google Pay', 'INF100', '555', '04 Dec 2026']) {
      expect(find.textContaining(t), findsWidgets, reason: t);
    }
    await tester.tap(_t('Share receipt'));
    await settle(tester);
    expect(shared, allOf(contains('Zephyr Court Residents'), contains('₹4,250'), contains('September 2023'), contains('INF100')));
    await tester.tap(_t('Close'));
    await settle(tester);
    expect(_t('Share receipt'), findsNothing);
    await _close(tester);
  });

  /// The bills a real server lists: a pending one and a paid one with the society's own receipt.
  List<Bill> serverBills() => [
        Bill(id: 'i2', month: 'May', group: 'Monthly Maintenance', amount: 4000, dueDate: _day(5)),
        Bill(
          id: 'i1-77',
          month: 'April',
          group: 'Monthly Maintenance',
          amount: 4000,
          dueDate: _day(-30),
          payment: BillPayment(paidAt: DateTime(2026, 4, 5, 10, 15), method: 'Cash', reference: '', receiptId: '77', receiptNo: '5001', bank: 'Test Bank', paidBy: 'Pat Resident'),
        ),
      ];

  testWidgets('a bill of the society\'s server: its charge and group on the cards, the Home card and the pay sheet', (tester) async {
    await _screen(tester, bills: serverBills());
    expect(_t('May · Monthly Maintenance'), findsOneWidget);
    await tester.tap(find.widgetWithText(PrimaryBtn, 'Pay'));
    await settle(tester);
    expect(find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().replaceAll('\u00A0', ' ').contains('Maintenance – May · Monthly Maintenance')), findsOneWidget);
    await back(tester);
    await _close(tester);
  });

  testWidgets('a receipt from the society: its own number, bank and payer show at once; its details are added when they arrive', (tester) async {
    final repo = _Repo(serverBills())..onReceipt = (id) async => const ReceiptFacts([('Receipt number', '5001'), ('Towards', 'April maintenance')]);
    await _screen(tester, repo: repo);
    await tester.tap(_t('Paid (1)'));
    await settle(tester);
    await tester.tap(_t('View receipt'));
    await settle(tester);
    expect(repo.receiptsAsked, ['77']);
    for (final x in ['April · Monthly Maintenance', 'Cash', '5001', 'Test Bank', 'Pat Resident', 'Towards', 'April maintenance']) {
      expect(find.textContaining(x), findsWidgets, reason: x);
    }
    expect(find.textContaining('Reference'), findsNothing); // none on it: no empty row
    expect(_t('Share receipt'), findsOneWidget);
    await back(tester); // the sheet stays open otherwise, and blocks the next test's sheet
    await _close(tester);
  });

  testWidgets('a receipt that is a file: one button hands it to the phone, once however often it is tapped', (tester) async {
    final shared = <(List<int>, String, String)>[];
    final repo = _Repo(serverBills())..onReceipt = (id) async => const ReceiptFile([1, 2, 3], 'application/pdf', 'receipt-77.pdf');
    final gate = Completer<void>(); // the phone's share sheet stays open until this completes
    await _screen(tester, repo: repo, onShareFile: (b, n, m) {
      shared.add((b, n, m));
      return gate.future;
    });
    await tester.tap(_t('Paid (1)'));
    await settle(tester);
    await tester.tap(_t('View receipt'));
    await settle(tester);
    expect(_t('Share receipt'), findsNothing);
    await tester.tap(_t('Open or share receipt'));
    await tester.pump();
    await tester.tap(_t('Open or share receipt'), warnIfMissed: false);
    await tester.pump();
    gate.complete();
    await settle(tester);
    expect(shared.map((x) => ('${x.$1}', x.$2, x.$3)), [('[1, 2, 3]', 'receipt-77.pdf', 'application/pdf')]);
    await back(tester); // the sheet stays open otherwise, and blocks the next test's sheet
    await _close(tester);
  });

  testWidgets('a receipt that cannot be loaded: it says so, the bill\'s own details and the text share stay, and Retry asks again', (tester) async {
    String? shared;
    final repo = _Repo(serverBills())..onReceipt = (id) async => throw StateError('500');
    await _screen(tester, repo: repo, onShare: (t) => shared = t);
    await tester.tap(_t('Paid (1)'));
    await settle(tester);
    await tester.tap(_t('View receipt'));
    await settle(tester);
    expect(_t('We couldn’t load the society’s receipt.'), findsOneWidget);
    expect(find.textContaining('5001'), findsWidgets);
    repo.onReceipt = (id) async => const ReceiptFacts([('Towards', 'April maintenance')]);
    await tester.tap(_t('Retry'));
    await settle(tester);
    expect(_t('We couldn’t load the society’s receipt.'), findsNothing);
    expect(find.textContaining('April maintenance'), findsWidgets);
    await tester.tap(_t('Share receipt'));
    await settle(tester);
    expect(shared, allOf(contains('April · Monthly Maintenance'), contains('Receipt no: 5001'), contains('Bank: Test Bank')));
    expect(repo.receiptsAsked, ['77', '77']);
    await back(tester); // the sheet stays open otherwise, and blocks the next test's sheet
    await _close(tester);
  });

  testWidgets('a bill paid in the app (no society receipt) never asks the server for one', (tester) async {
    final repo = _Repo([_open1('o', 'October 2023'), _paid1('s', 'September 2023')]);
    await _screen(tester, repo: repo);
    await tester.tap(_t('Paid (1)'));
    await settle(tester);
    await tester.tap(_t('View receipt'));
    await settle(tester);
    expect(repo.receiptsAsked, isEmpty);
    expect(_t('Share receipt'), findsOneWidget);
    await back(tester); // the sheet stays open otherwise, and blocks the next test's sheet
    await _close(tester);
  });

  testWidgets('Pay: UPI is greyed with a note while the society has no UPI ID; card and net banking are open', (tester) async {
    await _screen(tester);
    await tester.tap(find.widgetWithText(PrimaryBtn, 'Pay'));
    await settle(tester);
    expect(_t('Credit or debit card'), findsOneWidget);
    expect(_t('Net banking'), findsOneWidget);
    expect(_t('UPI'), findsOneWidget);
    expect(_t('UPI isn’t set up for your society yet'), findsOneWidget);
    final fade = tester.widget<Opacity>(find.ancestor(of: _t('UPI'), matching: find.byType(Opacity)).first);
    expect(fade.opacity, lessThan(1));
    await tester.tap(_t('UPI'));
    await settle(tester);
    expect(_t('Choose UPI app'), findsNothing); // a tap on it does nothing
    expect(_t('Net banking'), findsOneWidget);
    await back(tester); // the chooser stays open otherwise, and blocks the next test's sheet
    await _close(tester);
  });

  testWidgets('a long UPI ID wraps on the Pay row and the UPI sheet at 360dp and 1.3x text: no overflow, none cut', (tester) async {
    const id = 'residents.welfare.association.block.c@okhdfcbank';
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    _upiApp('');
    await _screen(tester, config: const PaymentConfig(upiId: id, payeeName: 'Residents Welfare Association Block C'));
    await tester.tap(find.widgetWithText(PrimaryBtn, 'Pay'));
    await settle(tester);
    expect(_t('Pay to\n$id'), findsOneWidget);
    await tester.tap(_t('UPI'));
    await settle(tester);
    expect(_t('Paying Residents Welfare Association Block C · $id'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await back(tester);
    await _close(tester);
  });

  testWidgets('UPI with the society\'s UPI ID: the apps at once, no UPI ID asked, the app gets the society, the amount and the note; success moves the bill', (tester) async {
    final uris = _upiApp('Status=SUCCESS&txnId=T1&ApprovalRefNo=777');
    final repo = _Repo([_open1('o', 'October 2023'), _paid1('s', 'September 2023')]);
    final s = await _screen(tester, config: _upi, repo: repo);
    await tester.tap(find.widgetWithText(PrimaryBtn, 'Pay'));
    await settle(tester);
    expect(_t('UPI isn’t set up for your society yet'), findsNothing);
    // The row shows the society's UPI ID, and a copy icon puts it on the clipboard (to check it in a UPI app).
    expect(_t('Pay to\nsociety@okaxis'), findsOneWidget);
    String? copied;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
      return null;
    });
    addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.tap(find.byWidgetPredicate((w) => w is AppIcon && w.name == 'copy'));
    await tester.pump();
    expect(copied, 'society@okaxis');
    expect(s.toastMsg, 'UPI ID copied');
    expect(_t('Choose UPI app'), findsNothing); // the copy icon is not a tap on the row
    await tester.tap(_t('UPI'));
    await settle(tester);
    expect(_t('Choose UPI app'), findsOneWidget);
    expect(find.byType(TextField), findsNothing); // no UPI ID, no receiver name to type
    expect(_t('Pay ₹4,250 to Zephyr Court Residents'), findsOneWidget);
    expect(_t('Paying Zephyr Court Residents · society@okaxis'), findsOneWidget);
    await tester.tap(_t('PhonePe'));
    await settle(tester);
    final q = Uri.parse(uris.single).queryParameters;
    expect((q['pa'], q['pn'], q['am'], q['cu'], q['tn']), ('society@okaxis', 'Zephyr Court Residents', '4250.00', 'INR', 'Maintenance - October 2023'));
    expect(RegExp(r'^INF\d{14}O[A-Z0-9]{4}$').hasMatch(q['tr']!), isTrue, reason: q['tr']); // our own reference, even on a personal ID
    expect(q.containsKey('mc'), isFalse); // no merchant code from the ERP: none sent
    await tester.pump(); // the leaving bill is dropped after its animation
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect((s.maintenance.pending.length, s.maintenance.paid.length), (0, 2));
    expect(_t('Pending (0)'), findsOneWidget);
    expect(_t('Paid (2)'), findsOneWidget);
    expect(_t('All clear 🎉'), findsOneWidget);
    expect(_t('October 2023'), findsNothing);
    expect(repo.recorded.length, 1);
    final att = (await s.clients.upiAttempts(_society))['o']!.single;
    expect((att['result'], att['app'], repo.recorded.single.$2), ('success', 'PhonePe', att['tr'])); // the bill's reference is the tr sent
    await tester.tap(_t('Paid (2)'));
    await settle(tester);
    expect(_t('October 2023'), findsOneWidget); // the newest paid bill is first
    expect(find.textContaining('PhonePe'), findsWidgets); // the card, and the toast
    await _close(tester);
  });

  testWidgets('UPI: a new tr on every attempt (Retry too), kept per bill with its time, amount, app and result; mc only with a merchant code', (tester) async {
    final uris = _upiApp('');
    final s = await _screen(tester, config: const PaymentConfig(upiId: 'society@okaxis', payeeName: 'Zephyr Court Residents', mcc: '8641'));
    await tester.tap(find.widgetWithText(PrimaryBtn, 'Pay'));
    await settle(tester);
    await tester.tap(_t('UPI'));
    await settle(tester);
    await tester.tap(_t('PhonePe'));
    await settle(tester);
    var q = Uri.parse(uris.single).queryParameters;
    expect(q['mc'], '8641');
    expect(RegExp(r'^INF\d{14}O[A-Z0-9]{4}$').hasMatch(q['tr']!), isTrue, reason: q['tr']); // INF + date and time + bill id "o" + random
    final first = q['tr'];
    await tester.tap(_t('Retry'));
    await settle(tester);
    q = Uri.parse(uris.last).queryParameters;
    expect(q['tr'], isNot(first)); // new for every attempt
    final kept = (await s.clients.upiAttempts(_society))['o']!;
    expect([for (final a in kept) a['tr']], [first, q['tr']]); // both kept, oldest first
    expect((kept.last['app'], kept.last['amount'], kept.last['result'], DateTime.tryParse('${kept.last['at']}') != null), ('PhonePe', 4250.0, 'failed', true)); // the app answered nothing
    await tester.tap(_t('Choose another app'));
    await settle(tester);
    await back(tester);
    await _close(tester);
  });

  testWidgets('UPI: the backend\'s order reference is sent as tr, with or without a merchant code; a failing order call falls back to ours', (tester) async {
    final uris = _upiApp('');
    final s = await _screen(tester, config: _upi);
    s.maintenance.orderRef = (b) async => 'ORD-${b.id}-77';
    await tester.tap(find.widgetWithText(PrimaryBtn, 'Pay'));
    await settle(tester);
    await tester.tap(_t('UPI'));
    await settle(tester);
    await tester.tap(_t('PhonePe'));
    await settle(tester);
    var q = Uri.parse(uris.single).queryParameters;
    expect((q['tr'], q.containsKey('mc')), ('ORDo77', false));
    expect([for (final a in (await s.clients.upiAttempts(_society))['o']!) a['tr']], ['ORDo77']);
    s.maintenance.orderRef = (b) async => throw StateError('offline');
    await tester.tap(_t('Retry'));
    await settle(tester);
    q = Uri.parse(uris.last).queryParameters;
    expect(RegExp(r'^INF\d{14}O[A-Z0-9]{4}$').hasMatch(q['tr']!), isTrue, reason: q['tr']); // no backend reference: ours, on a personal ID too
    expect(q.containsKey('mc'), isFalse);
    await tester.tap(_t('Choose another app'));
    await settle(tester);
    await back(tester);
    await _close(tester);
  });

  testWidgets('UPI: a cancelled payment shows "not completed" and leaves the bill Pending; a Retry asks the app again', (tester) async {
    final uris = _upiApp('');
    final s = await _screen(tester, config: _upi);
    await tester.tap(find.widgetWithText(PrimaryBtn, 'Pay'));
    await settle(tester);
    await tester.tap(_t('UPI'));
    await settle(tester);
    await tester.tap(_t('PhonePe'));
    await settle(tester);
    expect(find.textContaining('Payment not'), findsOneWidget);
    expect(s.maintenance.pending.length, 1);
    await tester.tap(_t('Retry'));
    await settle(tester);
    expect(uris.length, 2);
    expect(s.maintenance.pending.length, 1);
    await tester.tap(_t('Choose another app'));
    await settle(tester);
    expect(_t('PhonePe'), findsOneWidget);
    await back(tester);
    await _close(tester);
  });

  testWidgets('UPI: a cancel that comes back "SUBMITTED" with no reference is "not completed": the bill keeps its Pay', (tester) async {
    _upiApp('Status=SUBMITTED');
    final s = await _screen(tester, config: _upi);
    await tester.tap(find.widgetWithText(PrimaryBtn, 'Pay'));
    await settle(tester);
    await tester.tap(_t('UPI'));
    await settle(tester);
    await tester.tap(_t('PhonePe'));
    await settle(tester);
    expect(find.textContaining('Payment not'), findsOneWidget);
    expect(s.maintenance.pending.single.isProcessing, isFalse);
    await tester.tap(_t('Choose another app'));
    await settle(tester);
    await back(tester);
    expect(find.widgetWithText(PrimaryBtn, 'Pay'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('a waiting UPI payment: no Pay, but Check status and Pay again (with the warning); after 15 minutes the bill is to pay as before', (tester) async {
    _upiApp('Status=SUBMITTED&txnId=T1');
    final s = await _screen(tester, config: _upi);
    await tester.tap(find.widgetWithText(PrimaryBtn, 'Pay'));
    await settle(tester);
    await tester.tap(_t('UPI'));
    await settle(tester);
    await tester.tap(_t('PhonePe'));
    await settle(tester);
    expect(s.maintenance.pending.single.isProcessing, isTrue);
    expect(_t('Pending (1)'), findsOneWidget);
    expect(_t('Payment pending'), findsOneWidget);
    expect(find.widgetWithText(PrimaryBtn, 'Pay'), findsNothing);
    // Check status asks the server again; it does not know of the payment, so the bill stays waiting.
    await tester.tap(_t('Check status'));
    await settle(tester);
    expect(s.toastMsg, 'Not confirmed yet. Check again in a few minutes.');
    expect(s.maintenance.pending.single.isProcessing, isTrue);
    // Pay again asks first, and Cancel changes nothing.
    await tester.tap(_t('Pay again'));
    await settle(tester);
    expect(_t('If money was deducted, don’t pay again — contact the society office.'), findsOneWidget);
    await tester.tap(_t('Cancel'));
    await settle(tester);
    expect(find.text('Credit or debit card'), findsNothing);
    await tester.tap(_t('Pay again'));
    await settle(tester);
    await tester.tap(find.widgetWithText(PrimaryBtn, 'Pay again'));
    await settle(tester);
    expect(find.text('Credit or debit card'), findsOneWidget); // the way to pay is open again
    await back(tester);
    // Never locked for good: 15 minutes without word and the bill is to pay again.
    await tester.pump(MaintenanceController.pendingFor);
    await tester.pump();
    expect((s.maintenance.pending.single.isProcessing, find.widgetWithText(PrimaryBtn, 'Pay').evaluate().length), (false, 1));
    expect(_t('Payment pending'), findsNothing);
    await _close(tester);
  });

  testWidgets('Check status: the server now has the bill paid, so it moves to Paid', (tester) async {
    _upiApp('Status=SUBMITTED&txnId=T1');
    final repo = _Repo([_open1('o', 'October 2023')]);
    final s = await _screen(tester, config: _upi, repo: repo);
    await tester.tap(find.widgetWithText(PrimaryBtn, 'Pay'));
    await settle(tester);
    await tester.tap(_t('UPI'));
    await settle(tester);
    await tester.tap(_t('PhonePe'));
    await settle(tester);
    repo.bills = [_paid1('o', 'October 2023')];
    await tester.tap(_t('Check status'));
    await settle(tester);
    expect(s.toastMsg, 'Payment confirmed');
    expect((s.maintenance.pending.length, s.maintenance.paid.length), (0, 1));
    await tester.pump(MaintenanceController.pendingFor); // the old waiting timer must not undo it
    await tester.pump();
    expect(s.maintenance.paid.length, 1);
    await _close(tester);
  });

  testWidgets('card and net banking sheets pay the bill they were opened for', (tester) async {
    final s = await _screen(tester, gateway: MockPaymentGateway(delay: const Duration(milliseconds: 50)));
    final bill = s.maintenance.pending.single;
    await tester.tap(find.widgetWithText(PrimaryBtn, 'Pay'));
    await settle(tester);
    await tester.tap(_t('Net banking'));
    await settle(tester);
    expect(find.textContaining('Kotak'), findsOneWidget);
    await tester.tap(_t('HDFC'));
    await settle(tester);
    await tester.tap(_t('Success'));
    await settle(tester);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(s.maintenance.paid.map((b) => b.id), contains(bill.id));
    expect(s.maintenance.bills!.firstWhere((b) => b.id == bill.id).payment!.method, 'HDFC Bank');
    await tester.pump(const Duration(seconds: 2));
    await _close(tester);
  });

  testWidgets('the Home card follows the bills: the next month and the total, then "All clear"', (tester) async {
    final s = await _screen(tester);
    await goTo(tester, Paths.home);
    expect(_t('OCTOBER MAINTENANCE'), findsOneWidget);
    expect(_t('₹4,250'), findsOneWidget);
    expect(_t('Pay now'), findsOneWidget);
    s.maintenance.markPaid(s.maintenance.pending.single, BillPayment(paidAt: DateTime.now(), method: 'PhonePe', reference: 'R'));
    await settle(tester);
    expect(_t('ALL CLEAR'), findsOneWidget);
    expect(_t('₹0 due'), findsOneWidget);
    expect(_t('View'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await _close(tester);
  });

  testWidgets('the Home card with no bills and a failed load says so and offers Retry, not Pay now', (tester) async {
    final s = await _screen(tester);
    await goTo(tester, Paths.home);
    s.maintenance
      ..bills = null
      ..err = 'We couldn’t load your bills'
      ..notifyListeners();
    await settle(tester);
    expect(_t('We couldn’t load your bills'), findsOneWidget);
    expect(_t('Retry'), findsOneWidget);
    expect(_t('Pay now'), findsNothing);
    await tester.pump(const Duration(seconds: 2));
    await _close(tester);
  });

  testWidgets('sign out drops the bills', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final s = await _screen(tester);
    expect(s.maintenance.bills, isNotNull);
    unawaited(s.leave());
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect((s.maintenance.bills, s.maintenance.config), (null, null));
    await tester.pump(const Duration(seconds: 2));
    await _close(tester);
  });
}

class _SlowRepo implements MaintenanceRepository {
  _SlowRepo(this.answer);
  final Future<List<Bill>> answer;
  @override
  Future<List<Bill>> list(ClientConfig c, SessionContext? x) => answer;
  @override
  Future<void> record(ClientConfig c, SessionContext? x, Bill bill, BillPayment p) async {}
  @override
  Future<ReceiptAnswer> receipt(ClientConfig c, SessionContext? x, String receiptId) async => throw StateError('no receipt');
}

class _Boom implements PaymentConfigRepository {
  @override
  Future<PaymentConfig> fetch(ClientConfig c, SessionContext? x) async => throw StateError('offline');
}

extension on Bill {
  Bill copyDue(DateTime d) => Bill(id: id, month: month, amount: amount, dueDate: d, payment: payment);
}

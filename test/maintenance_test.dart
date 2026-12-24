import 'dart:async';

import 'package:community_app/app/app.dart';
import 'package:community_app/app/app_state.dart';
import 'package:community_app/app/routes.dart';
import 'package:community_app/payments/gateway.dart';
import 'package:community_app/tenant/auth.dart';
import 'package:community_app/tenant/client.dart';
import 'package:community_app/tenant/demo_resident.dart';
import 'package:community_app/tenant/maintenance.dart';
import 'package:community_app/tenant/settings.dart';
import 'package:community_app/tenant/tenants.dart';
import 'package:community_app/widgets/controls.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
}

class _Cfg implements PaymentConfigRepository {
  const _Cfg(this.config);
  final PaymentConfig config;
  @override
  Future<PaymentConfig> fetch(ClientConfig c, SessionContext? x) async => config;
}

/// A 360x800 phone, signed in, on the Maintenance screen.
Future<AppState> _screen(WidgetTester tester, {List<Bill>? bills, PaymentConfig config = const PaymentConfig(), _Repo? repo, void Function(String)? onShare, PaymentGateway? gateway}) async {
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

    test('bills from the server: rows without an id, month or amount are skipped; "pending" is not paid', () {
      final list = parseBills({
        'status': true,
        'data': {
          'bills': [
            {'id': 1, 'month': 'October 2023', 'amount': '4250.00', 'due_date': '2026-12-31'},
            {'id': 2, 'month': 'September 2023', 'amount': 4250, 'paid_at': '2026-12-04T09:30:00', 'method': 'Google Pay', 'reference': 'INF1', 'status': 'success'},
            {'id': 3, 'month': 'August 2023', 'amount': 4250, 'paid_at': '2026-12-04T09:30:00', 'method': 'PhonePe', 'reference': 'INF2', 'status': 'pending'},
            {'id': 4, 'month': 'no amount'},
            {'month': 'no id', 'amount': 1},
          ],
        },
      });
      expect([for (final b in list) (b.id, b.isPaid, b.isProcessing)], [('1', false, false), ('2', true, false), ('3', false, true)]);
      expect(list.first.dueDate, DateTime(2026, 12, 31));
      expect(() => parseBills({'status': false}), throwsFormatException);
      expect(() => parseBills('nope'), throwsA(anything));
    });

    test('UPI is offered only with a UPI ID that looks like one; a release build never takes the debug one', () async {
      expect(const PaymentConfig().upiReady, isFalse);
      expect(const PaymentConfig(upiId: 'not a vpa').upiReady, isFalse);
      expect(_upi.upiReady, isTrue);
      expect((await debugPaymentConfig(release: false).fetch(_society, null)).upiReady, isFalse); // nothing given: nothing set
      expect((await debugPaymentConfig(release: false, id: 'debug.test@invalid').fetch(_society, null)).upiId, 'debug.test@invalid');
      expect((await debugPaymentConfig(release: true, id: 'debug.test@invalid').fetch(_society, null)).upiId, isNull);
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

  testWidgets('UPI with the society\'s UPI ID: the apps at once, no UPI ID asked, the app gets the society, the amount and the note; success moves the bill', (tester) async {
    final uris = _upiApp('Status=SUCCESS&txnId=T1&ApprovalRefNo=777');
    final repo = _Repo([_open1('o', 'October 2023'), _paid1('s', 'September 2023')]);
    final s = await _screen(tester, config: _upi, repo: repo);
    await tester.tap(find.widgetWithText(PrimaryBtn, 'Pay'));
    await settle(tester);
    expect(_t('UPI isn’t set up for your society yet'), findsNothing);
    await tester.tap(_t('UPI'));
    await settle(tester);
    expect(_t('Choose UPI app'), findsOneWidget);
    expect(find.byType(TextField), findsNothing); // no UPI ID, no receiver name to type
    expect(_t('Pay ₹4,250 to Zephyr Court Residents'), findsOneWidget);
    await tester.tap(_t('PhonePe'));
    await settle(tester);
    final q = Uri.parse(uris.single).queryParameters;
    expect((q['pa'], q['pn'], q['am'], q['cu'], q['tn']), ('society@okaxis', 'Zephyr Court Residents', '4250.00', 'INR', 'Maintenance – October 2023'));
    expect(RegExp(r'^[A-Z0-9]{10,35}$').hasMatch(q['tr']!), isTrue);
    await tester.pump(); // the leaving bill is dropped after its animation
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect((s.maintenance.pending.length, s.maintenance.paid.length), (0, 2));
    expect(_t('Pending (0)'), findsOneWidget);
    expect(_t('Paid (2)'), findsOneWidget);
    expect(_t('All clear 🎉'), findsOneWidget);
    expect(_t('October 2023'), findsNothing);
    expect(repo.recorded.length, 1);
    await tester.tap(_t('Paid (2)'));
    await settle(tester);
    expect(_t('October 2023'), findsOneWidget); // the newest paid bill is first
    expect(find.textContaining('PhonePe'), findsWidgets); // the card, and the toast
    await _close(tester);
  });

  testWidgets('UPI: a cancelled payment shows "not completed" and leaves the bill Pending; a Retry gets a new reference', (tester) async {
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
    expect(uris[0].split('tr=').last == uris[1].split('tr=').last, isFalse);
    expect(s.maintenance.pending.length, 1);
    await tester.tap(_t('Choose another app'));
    await settle(tester);
    expect(_t('PhonePe'), findsOneWidget);
    await back(tester);
    await _close(tester);
  });

  testWidgets('a UPI payment still waiting on the bank keeps the bill under Pending, with no Pay, so it cannot be paid twice', (tester) async {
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
    await tester.pump(const Duration(seconds: 2));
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
}

class _Boom implements PaymentConfigRepository {
  @override
  Future<PaymentConfig> fetch(ClientConfig c, SessionContext? x) async => throw StateError('offline');
}

extension on Bill {
  Bill copyDue(DateTime d) => Bill(id: id, month: month, amount: amount, dueDate: d, payment: payment);
}

import 'package:community_app/app/app.dart';
import 'package:community_app/app/app_state.dart';
import 'package:community_app/screens/register_community_screen.dart';
import 'package:community_app/widgets/app_icon.dart';
import 'package:community_app/widgets/bits.dart';
import 'package:community_app/widgets/tab_bar.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

String? check(String id, String v) => allFields.firstWhere((f) => f.id == id).chk!(v);

void main() {
  test('mask() matches the HTML', () {
    expect(maskContact('abhi@mail.com'), 'ab***@mail.com');
    expect(maskContact('a@x.io'), 'a***@x.io');
    expect(maskContact('username'), 'your registered contact');
  });

  test('register community validators', () {
    expect(check('kMob', '+91 98200-11234'), isNull);
    expect(check('kMob', '12345'), isNotNull);
    expect(check('kAlt', ''), isNull);
    expect(check('aPin', '380015'), isNull);
    expect(check('aPin', '38001'), isNotNull);
    expect(check('kMail', 'a@b.co'), isNull);
    expect(check('kMail', 'a@b.c'), isNotNull);
    expect(check('cUnits', '0'), isNotNull);
    expect(check('cUnits', '120'), isNull);
  });

  test('dark logo filter: navy turns white, orange stays', () {
    List<int> apply(List<int> c) => [for (var r = 0; r < 3; r++) (logoOnDark[r * 5 + 2] * c[2] + logoOnDark[r * 5 + 4]).round().clamp(0, 255)];
    expect(apply([0x22, 0x34, 0x4B]), [255, 255, 255]);
    expect(apply([0xD3, 0x54, 0x00]), [0xD3, 0x54, 0x00]);
  });

  test('OTP resend timer counts down from 30', () {
    final f = OtpFlow()..startTimer();
    expect(f.left, 30);
    f.dispose();
  });

  testWidgets('app starts on the registration screen after the splash', (tester) async {
    await tester.pumpWidget(const CommunityApp());
    // The splash timer waits for the first rasterized frame, which a test never reports; end it directly.
    AppScope.of(tester.element(find.byType(Shell))).endSplash();
    await tester.pump(const Duration(milliseconds: 2500));
    expect(find.textContaining('Let’s find your'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(find.text('Enter your registration number to continue.'), findsOneWidget);
  });

  testWidgets('tabs swipe, tap and keep their scroll; Back goes maintenance -> tab -> Home -> exit', (tester) async {
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      calls.add(c.method);
      return null;
    });
    await tester.pumpWidget(const CommunityApp());
    final s = AppScope.of(tester.element(find.byType(Shell)))
      ..endSplash()
      ..show('home');
    Future<void> settle() async {
      await tester.pump(); // a new animation starts its clock on this frame
      await tester.pump(const Duration(seconds: 1));
    }
    Future<void> back() async {
      await tester.binding.handlePopRoute();
      await settle();
    }

    await settle();
    s.scrolls['home']!.jumpTo(120); // must survive the trip to Settings and back
    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
    await settle();
    expect((s.current, s.pages.page), ('search', 1.0));

    await tester.tap(find.descendant(of: find.byType(GlassTabBar), matching: find.byType(AppIcon)).at(4));
    await settle();
    expect((s.current, s.pages.page), ('settings', 4.0));

    s.go('maintenance');
    await settle();
    await back();
    expect((s.current, s.pages.page), ('settings', 4.0));
    await back();
    expect((s.current, s.pages.page, s.scrolls['home']!.offset), ('home', 0.0, 120.0));
    expect(calls, isNot(contains('SystemNavigator.pop')));
    await back();
    expect(calls, contains('SystemNavigator.pop'));
  });
}

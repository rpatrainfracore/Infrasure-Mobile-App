import 'dart:async';

import 'package:flutter/widgets.dart';

import '../core/css.dart';
import '../widgets/box.dart';

/// Section ids in DOM order (later ones paint on top).
const viewIds = ['login', 'otplogin', 'reset', 'register', 'noreg', 'regcom', 'home', 'search', 'notifications', 'profile', 'settings', 'maintenance'];
const tabIds = ['home', 'search', 'notifications', 'profile', 'settings'];
const authIds = ['login', 'register', 'noreg', 'regcom', 'otplogin', 'reset'];

/// The `<script>` state and navigation of Community_2.html.
class AppState extends ChangeNotifier {
  String current = 'register', origin = 'home';
  int squish = 0;
  bool splash = true, busy = false;

  bool paid = false;
  String method = 'UPI'; // shown in the toast: 'card', 'net banking' or 'UPI'
  final dots = <int>{0, 1};
  String synced = 'Last synced at 8:14 AM';

  String toastMsg = '';
  bool toastOn = false;
  Timer? _toastTimer;

  final reg = TextEditingController();
  bool regErr = false;

  final ol = OtpFlow(), rs = OtpFlow();
  final scrolls = {for (final v in viewIds) v: ScrollController()};

  /// The five tabs side by side: swiped by the user, or moved here when a tab is shown.
  final pages = PageController();

  /// True while the pager is between tabs (swiped or sliding). Neither of these notifies the app:
  /// only the glass, the background and the tab bar listen, so a swipe rebuilds nothing else.
  final moving = ValueNotifier(false);

  /// During a finger swipe, the tab the page is mostly over (the tab bar shows it right away); else null.
  final swipeTab = ValueNotifier<String?>(null);

  /// The background's still glass backdrop while [moving]: the glass in the tabs shows it instead of blurring live.
  final frost = ValueNotifier<Frost?>(null);

  /// Bumped instead of notifying the app when only the tab changed: then just the tab bar has anything to show.
  final tabBar = ValueNotifier(0);

  bool get auth => authIds.contains(current);
  String get activeTab => current == 'maintenance' ? origin : current;

  void show(String id) {
    FocusManager.instance.primaryFocus?.unfocus(); // hidden inputs lose focus
    final from = current;
    current = id;
    if (!authIds.contains(id)) squish++;
    final i = tabIds.indexOf(id), p = pages.hasClients ? pages.page : null;
    if (i >= 0 && p != null && (p - i).abs() > .001) {
      // Slide between visible tabs; from anywhere else the tabs are hidden, so just jump.
      if (tabIds.contains(from)) {
        pages.animateToPage(i, duration: const Duration(milliseconds: 300), curve: Ease.css);
      } else {
        pages.jumpToPage(i);
      }
    }
    // A whole-app rebuild here costs frames just as a swipe lands.
    tabIds.contains(from) && tabIds.contains(id) ? tabBar.value++ : notifyListeners();
  }

  void go(String id) {
    if (id == 'otplogin') ol.reset();
    if (id == 'reset') rs.reset();
    if (id == 'maintenance' && tabIds.contains(current)) origin = current;
    show(id);
  }

  void tab(String id) {
    if (current == id || (current == 'maintenance' && origin == id && id == 'home')) {
      final s = scrolls[id]!;
      if (s.hasClients) s.animateTo(0, duration: const Duration(milliseconds: 450), curve: Curves.easeInOut);
      if (current != id) show(id);
      return;
    }
    show(id);
  }

  void toast(String m) {
    toastMsg = m;
    toastOn = true;
    _toastTimer?.cancel();
    _toastTimer = Timer(const Duration(milliseconds: 1800), () {
      toastOn = false;
      notifyListeners();
    });
    notifyListeners();
  }

  /// Glass loading overlay, then the next step.
  void load(VoidCallback next, {int ms = 900}) {
    busy = true;
    notifyListeners();
    Timer(Duration(milliseconds: ms), () {
      busy = false;
      notifyListeners();
      next();
    });
  }

  /// `setTimeout`
  void later(int ms, VoidCallback f) => Timer(Duration(milliseconds: ms), f);

  void endSplash() {
    splash = false;
    notifyListeners();
  }

  void setMethod(String m) {
    method = m;
    notifyListeners();
  }

  void pay() {
    paid = true;
    notifyListeners();
    toast('₹4,250 paid via $method');
  }

  void readNotification(int i) {
    if (dots.remove(i)) notifyListeners();
  }

  void sync(String time) {
    synced = 'Last synced at $time';
    notifyListeners();
    toast('All synced');
  }

  void setRegErr(bool v) {
    if (regErr == v) return;
    regErr = v;
    notifyListeners();
  }

  @override
  void dispose() {
    _toastTimer?.cancel();
    reg.dispose();
    pages.dispose();
    moving.dispose();
    swipeTab.dispose();
    frost.dispose();
    tabBar.dispose();
    ol.dispose();
    rs.dispose();
    for (final s in scrolls.values) {
      s.dispose();
    }
    super.dispose();
  }
}

/// OTP login / reset password flow (`otpSetup`, `startTimer`, `resetFlow`).
class OtpFlow extends ChangeNotifier {
  final id = TextEditingController(), code = TextEditingController(), pw = TextEditingController(), conf = TextEditingController();
  final idFocus = FocusNode(), codeFocus = FocusNode();
  bool idErr = false, step2 = false, errOn = false;
  String err = '';
  int left = 0; // seconds shown on "Resend OTP in Ns"; 0 = enabled
  Timer? _t;

  void update(VoidCallback f) {
    f();
    notifyListeners();
  }

  void startTimer() {
    _t?.cancel();
    var s = 30;
    void tick() {
      if (s > 0) {
        left = s;
        s--;
      } else {
        left = 0;
        _t?.cancel();
      }
      notifyListeners();
    }

    tick();
    _t = Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }

  void stopTimer() => _t?.cancel();

  void reset() {
    _t?.cancel();
    for (final c in [id, code, pw, conf]) {
      c.clear();
    }
    step2 = false;
    idErr = false;
    errOn = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _t?.cancel();
    for (final c in [id, code, pw, conf]) {
      c.dispose();
    }
    idFocus.dispose();
    codeFocus.dispose();
    super.dispose();
  }
}

/// Provides [AppState] to the tree and rebuilds dependents on change.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);
  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

/// `mask()` from the HTML: "ab***@mail.com" or a generic phrase.
String maskContact(String v) {
  final i = v.indexOf('@');
  return i > 0 ? '${v.substring(0, i < 2 ? i : 2)}***${v.substring(i)}' : 'your registered contact';
}

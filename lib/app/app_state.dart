import 'dart:async';

import 'package:flutter/widgets.dart';

import '../core/css.dart';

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
  String method = 'UPI';
  final dots = <int>{0, 1};
  String synced = 'Last synced 8:14 AM';

  String toastMsg = '';
  bool toastOn = false;
  Timer? _toastTimer;

  final reg = TextEditingController();
  bool regErr = false;

  final ol = OtpFlow(), rs = OtpFlow();
  final scrolls = {for (final v in viewIds) v: ScrollController()};

  /// The five tabs side by side: swiped by the user, or moved here when a tab is shown.
  final pages = PageController();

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
    notifyListeners();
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
    toast('Demo payment via $method successful');
  }

  void readNotification(int i) {
    if (dots.remove(i)) notifyListeners();
  }

  void sync(String time) {
    synced = 'Last synced $time';
    notifyListeners();
    toast('Data synced');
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

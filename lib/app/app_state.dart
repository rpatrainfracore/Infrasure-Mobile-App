import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../core/launch.dart' as core_launch;
import '../core/photo_picker.dart';
import '../core/share.dart' as core_share;
import '../payments/gateway.dart';
import '../payments/upi.dart';
import '../tenant/auth.dart';
import '../feed/feed.dart';
import '../feed/feed_controller.dart';
import '../tenant/biometrics.dart';
import '../tenant/buildings.dart';
import '../tenant/client.dart';
import '../tenant/demo_resident.dart';
import '../tenant/financial_years.dart';
import '../tenant/helpdesk.dart';
import '../tenant/launcher_icon.dart';
import '../tenant/maintenance.dart';
import '../tenant/module_data.dart';
import '../tenant/my_building.dart';
import '../tenant/my_approvals.dart';
import '../tenant/my_bookings.dart';
import '../tenant/my_committee.dart';
import '../tenant/my_tenants.dart';
import '../tenant/my_profile.dart';
import '../tenant/permissions.dart';
import '../tenant/logo_cache.dart';
import '../tenant/settings.dart';
import '../tenant/store.dart';
import '../tenant/tenants.dart';
import '../theme/brand.dart';

/// The app's state: society, session, lock, payments, feed, notifications. Where the app is (which screen) is the
/// router's: see routes.dart.
class AppState extends ChangeNotifier {
  /// The saved state decides where the router starts: Home with a valid session, Login with only a society, else Register.
  AppState({TenantRepository? tenants, FeedRepository? feedRepo, ClientSettingsRepository? settingsRepo, BuildingRepository? buildingRepo, FinancialYearRepository? financialYearRepo, this._helpdeskRepo, PhotoPicker? photos, this._maintenanceRepo, this._paymentConfigRepo, this._permissionRepo, this._myBuildingRepo, this._committeeRepo, this._tenantsRepo, this._bookingsRepo, this._approvalsRepo, this._profileRepo, Future<void> Function(String text)? share, Future<bool> Function(Uri uri)? openLink, Future<void> Function(List<int> bytes, String name, String mime)? shareFile, AuthRepository? auth, ClientStore? clients, BrandController? brand, PaymentGateway? gateway, BiometricService? bio, LogoCache? logos, Duration? lockAfter, this.client, this.session, this.settings, this.bioOn = false, this.hideRecents = false})
      : tenants = tenants ?? MockTenantRepository(),
        feed = FeedController(feedRepo ?? MockFeedRepository()),
        logos = logos ?? LogoCache(),
        lockAfter = lockAfter ?? const Duration(seconds: int.fromEnvironment('LOCK_AFTER_SECONDS', defaultValue: 300)),
        bio = bio ?? DeviceBiometrics(),
        // A saved session with biometric unlock on opens behind the lock screen.
        locked = bioOn && client != null && session != null,
        gateway = gateway ?? MockPaymentGateway(),
        shareText = share ?? core_share.shareText,
        openLink = openLink ?? core_launch.openUri,
        shareFile = shareFile ?? core_share.shareFile,
        settingsRepo = settingsRepo ?? MockClientSettingsRepository(),
        buildingRepo = buildingRepo ?? MockBuildingRepository(),
        financialYearRepo = financialYearRepo ?? const LoginFinancialYears(),
        photos = photos ?? const DevicePhotoPicker(),
        auth = auth ?? MockAuthRepository(),
        clients = clients ?? ClientStore(MemoryStore()),
        brand = brand ?? BrandController() {
    // Data that belongs to a context loads again when it changes: each repository's holder adds a line here.
    _contextSub = contextChanges.listen((_) {
      feed.refresh().ignore();
      helpdesk.reset();
      maintenance.reset();
      maintenance.load().ignore();
      for (final l in _loaders) {
        l.reload();
      }
      permissions.load().ignore();
    });
    permissions.addListener(() {
      notifyListeners(); // Home, the tabs and Search follow what the resident may use
      _loadNoticeSources();
    });
    // The bell counts what these modules hold.
    maintenance.addListener(notifyListeners);
    approvals.addListener(notifyListeners);
    profile.addListener(notifyListeners);
    bookings.addListener(notifyListeners);
    this.clients.onForbidden = () => permissions.forbidden(); // a 403 from any call: ask again now
  }

  final TenantRepository tenants;

  /// The Community tab's posts for the connected society.
  final FeedController feed;

  /// Societies' logos from the ERP, kept on the phone.
  final LogoCache logos;

  /// Card and net banking payments (test mode until a real gateway is wired in).
  final PaymentGateway gateway;

  /// The phone's share sheet (a receipt).
  final Future<void> Function(String text) shareText;

  /// The phone's dialer and mail app (a committee member's call and e-mail buttons); false when none can.
  final Future<bool> Function(Uri uri) openLink;

  /// The phone's share sheet for a file (a receipt's PDF): its bytes, name and type.
  final Future<void> Function(List<int> bytes, String name, String mime) shareFile;
  final MaintenanceRepository? _maintenanceRepo;
  final PaymentConfigRepository? _paymentConfigRepo;

  /// The resident's bills and the society's payment settings. Until the society's server serves them it runs on the demo
  /// bills; UPI comes from the ERP's client answer (a debug or profile build may be given a test UPI ID instead).
  late final maintenance = MaintenanceController(_maintenanceRepo ?? DemoOrServerMaintenance(HttpMaintenanceRepository(clients, refresh: (c, s) => auth.refresh(c, s))), _paymentConfigRepo ?? ClientPaymentConfig(debugPaymentConfig(), true), () => client, () => me);
  final PermissionRepository? _permissionRepo;
  final MyBuildingRepository? _myBuildingRepo;

  /// The resident's building (My Building); it talks to the society's server as the signed-in resident.
  late final myBuilding = MyBuildingController(_myBuildingRepo ?? HttpMyBuildingRepository(clients, refresh: (c, s) => auth.refresh(c, s)), () => client, () => me);

  /// The society's own server, as the signed-in resident (every module below reads from it).
  late final _api = ServerApi(clients, refresh: (c, s) => auth.refresh(c, s));

  /// A module's data: dropped with a change of society, building, year or sign-in, and loaded when its screen opens.
  LoadController<T> _loader<T>(ModuleRepository<T> r, String what, T Function() demo) => LoadController<T>(() => client, () => me, what: what, fetch: r.fetch, ready: () => r.ready, demo: demo);

  final ModuleRepository<Committee>? _committeeRepo;

  /// The committee (My Committee).
  late final committee = _loader(_committeeRepo ?? HttpModuleRepository(_api, committeePath, parseCommittee), 'the committee', () => Committee.empty);

  final ModuleRepository<MyTenants>? _tenantsRepo;

  /// The tenants of the resident's unit (My Tenants).
  late final myTenants = _loader(_tenantsRepo ?? HttpModuleRepository(_api, tenantsPath, parseMyTenants), 'your tenants', () => MyTenants.empty);

  final BookingsRepository? _bookingsRepo;

  /// The resident's amenity bookings (My Bookings), and cancelling one.
  late final bookings = BookingsController(_bookingsRepo ?? HttpBookingsRepository(_api), () => client, () => me);

  final ApprovalsRepository? _approvalsRepo;

  /// The resident's approval requests (My Approvals), and answering one.
  late final approvals = ApprovalsController(_approvalsRepo ?? HttpApprovalsRepository(_api), () => client, () => me);

  final ModuleRepository<MyProfile>? _profileRepo;

  /// The resident's own details (My Profile, the Profile tab).
  late final profile = _loader(_profileRepo ?? HttpModuleRepository(_api, profilePath, parseMyProfile), 'your profile', () => DemoResidentData.profile);

  late final List<LoadController<Object?>> _loaders = [myBuilding, committee, myTenants, bookings, approvals, profile];

  /// Which modules the signed-in resident may use (the society's menu permissions): kept per user on the phone and asked
  /// again after sign-in, at start and on resume. A demo server's session has all of them.
  late final permissions = PermissionController(
    _permissionRepo ?? debugFlip(HttpPermissionRepository(clients, refresh: (c, s) => auth.refresh(c, s))),
    clients,
    () => client,
    () => me,
    onExpired: () => usePassword(message: AuthError.sessionEnded.message).ignore(),
  );
  final ClientSettingsRepository settingsRepo;
  final BuildingRepository buildingRepo;
  final FinancialYearRepository financialYearRepo;

  /// Camera and gallery, for a ticket's photos.
  final PhotoPicker photos;
  final HelpdeskRepository? _helpdeskRepo;

  /// The Helpdesk's tickets and options; by default it talks to the society's server as the signed-in resident.
  late final helpdesk = HelpdeskController(_helpdeskRepo ?? HttpHelpdeskRepository(clients, refresh: (c, s) => auth.refresh(c, s)), () => client, () => me);
  final AuthRepository auth;
  final ClientStore clients;
  final BiometricService bio;

  /// Biometric login is on for the connected society; the phone can do it at all.
  bool bioOn, bioAvailable = false;

  /// Settings > Security > "Hide app in Recents", saved per society (off by default). On: Recents shows a blank card,
  /// screenshots are blocked and the app covers itself when it goes away.
  bool hideRecents;

  /// The Settings switch: saves for the connected society and tells Android.
  Future<void> setHideRecentsOn(bool on) async {
    final c = client;
    hideRecents = on;
    if (!on) away = false;
    notifyListeners();
    setHideRecents(on).ignore();
    if (c != null) await _keep(clients.saveHideRecents(c, on));
  }

  /// The lock screen is up: the session is kept, the app hidden until a fingerprint / face (or the password).
  bool locked;

  /// Why the last check on the lock screen did not unlock (it then offers "Try again" and "Use phone PIN"); null before one fails.
  String? lockMsg;

  /// Offline or no answer from the server: the session is checked again after this long.
  static const retryAfter = Duration(minutes: 1);
  Timer? _retry;

  /// Set after a first sign-in when the phone can do biometrics and the resident was never asked; the app shows the offer.
  bool bioOffer = false;

  /// The root navigator: screens pushed over the tabs, sheets, and the biometric offer open on it.
  final navigatorKey = GlobalKey<NavigatorState>();

  /// Back after this long in the background, the app locks again (5 minutes; shorter for testing with --dart-define).
  final Duration lockAfter;
  DateTime? _bgAt;
  bool _unlocking = false;
  DateTime? _checkEnded;

  /// Back on the lock screen leaves the app, except while the fingerprint prompt is up or just closed: closing the
  /// system prompt with Back can deliver that same Back to the app, and then the lock screen (Try again) must stay.
  bool get backLeavesLock => !_unlocking && (_checkEnded == null || DateTime.now().difference(_checkEnded!) > const Duration(seconds: 1));
  final BrandController brand;

  /// The connected society and the signed-in session with it.
  ClientConfig? client;
  Session? session;

  /// Who is signed in, from the society's login answer: null with no session, and for the demo servers' sessions (the
  /// screens then show the demo resident).
  SessionContext? get me => session?.context;

  /// The financial year to show: the server's label; "Not set" when a real sign-in came without one; the demo's for a
  /// demo server's session.
  String get financialYear => me == null ? DemoResidentData.financialYear : (me!.financialYearLabel ?? 'Not set');

  /// The years the resident can switch between (null until loaded, empty with none), loading, and why they could not be
  /// loaded. Always includes the year they are on.
  List<FinancialYear>? financialYears;
  bool financialYearsLoading = false;
  String? financialYearsErr;

  /// Every change of who is signed in where (today: the financial year) is announced here, once it is saved: whatever
  /// holds data for the old context subscribes and loads again, so no screen shows one year's data under another's name.
  Stream<SessionContext> get contextChanges => _contextChanges.stream;
  final _contextChanges = StreamController<SessionContext>.broadcast();
  StreamSubscription<SessionContext>? _contextSub;

  /// The connected society's name from the ERP, wherever the app says who it is; Infrasure's with none.
  String get clientName => client?.name ?? infrasure.name;

  /// The connected society's settings (sign-in methods and more), cached and refreshed at startup.
  ClientSettings? settings;

  /// The sign-in screen's Building field: the society's buildings (null until loaded), whether they are loading, why
  /// they could not be, and the one the resident chose (the last one for this society, or the only one).
  List<Building>? buildings;
  bool buildingsLoading = false;
  String? buildingsErr;
  Building? building;

  bool splash = true, busy = false;

  /// The resident's notifications. A demo server's session has the demo's; a real one's are what its modules say now: the
  /// bills to pay, the requests waiting for an answer, the next booking (the ERP has no notification feed of its own yet).
  final _notices = DemoResidentData.notices(DateTime.now());
  final _read = <int>{};

  /// The notifications of the modules the resident may use.
  List<AppNotice> get notices => me == null ? [for (final n in _notices) if (n.module == null || permissions.allows(n.module!)) n] : _liveNotices();

  /// The ids of [notices] not yet read: the demo starts with its own unread ones, a real session with all.
  Set<int> get unread => {
        for (final n in notices)
          if (!_read.contains(n.id) && (me != null || DemoResidentData.unreadNotices.contains(n.id))) n.id,
      };

  /// How many of [notices] are unread (the bell's number).
  int get unreadCount => unread.length;

  List<AppNotice> _liveNotices() {
    final now = DateTime.now(), bills = maintenance.pending, waiting = approvals.data?.pending.length ?? 0;
    final next = bookings.data?.of(BookingPhase.upcoming, now).firstOrNull;
    final due = bills.map((b) => b.dueDate).whereType<DateTime>().fold<DateTime?>(null, (a, d) => a == null || d.isBefore(a) ? d : a);
    // The id follows what it says: a new bill is a new, unread notification.
    AppNotice make(AppModule m, String icon, String title, String body) => AppNotice(id: Object.hash(m.key, body) & 0x3fffffff, icon: icon, title: title, body: body, at: now, module: m, live: true);
    return [
      if (permissions.allows(AppModule.myMaintenance) && bills.isNotEmpty) make(AppModule.myMaintenance, 'tool', 'Maintenance due', '${rupees(maintenance.totalDue)}${due == null ? '' : ' due on ${ticketDate(due)}'}'),
      if (permissions.allows(AppModule.myApprovals) && waiting > 0) make(AppModule.myApprovals, 'chksq', 'Approvals waiting', waiting == 1 ? '1 request needs your answer' : '$waiting requests need your answer'),
      if (permissions.allows(AppModule.myBookings) && next != null) make(AppModule.myBookings, 'calchk', 'Upcoming booking', [next.title, ?next.when].join(' · ')),
    ];
  }

  /// The bell reads the approvals and bookings: ask for them once the modules the resident may use are known.
  void _loadNoticeSources() {
    if (me == null) return;
    if (permissions.allows(AppModule.myProfile)) profile.load().ignore(); // Home greets the account's name
    if (permissions.allows(AppModule.myApprovals)) approvals.load().ignore();
    if (permissions.allows(AppModule.myBookings)) bookings.load().ignore();
  }
  String synced = 'Last synced at 8:14 AM';

  String toastMsg = '';
  bool toastOn = false;
  Timer? _toastTimer;

  final reg = TextEditingController();
  String? regErr; // shown under the registration number

  /// Login fields live here so leaving a society wipes them (no password lingers for the next one).
  final loginId = TextEditingController(), loginPw = TextEditingController();
  String? loginErr;

  final _timers = <Timer>{};

  /// The Home search's recent queries (newest first, at most [maxRecent]), saved per society.
  List<String> recent = [];
  static const maxRecent = 5;

  Future<void> loadRecent() async {
    final c = client;
    if (c == null) return;
    try {
      final saved = await clients.recentSearches(c);
      if (client != c || session == null) return;
      recent = saved;
      notifyListeners();
    } catch (e) {
      debugPrint('Recent searches not read: $e');
    }
  }

  void addRecent(String q) {
    final t = q.trim();
    if (t.isEmpty) return;
    _saveRecent([t, ...recent.where((x) => x.toLowerCase() != t.toLowerCase())].take(maxRecent).toList());
  }

  void clearRecent() => _saveRecent([]);

  void _saveRecent(List<String> l) {
    recent = l;
    notifyListeners();
    final c = client;
    if (c != null) _keep(clients.saveRecentSearches(c, l));
  }

  /// Community's own search (posts only): open, and what is typed in it.
  bool postSearch = false;
  final postQuery = TextEditingController();
  void setPostSearch(bool on) {
    postSearch = on;
    if (on) {
      feed.loadAll(client).ignore();
    } else {
      postQuery.clear();
      FocusManager.instance.primaryFocus?.unfocus();
    }
    notifyListeners();
  }

  /// Everything typed, found or read, gone with the session.
  void _dropPersonal() {
    _read.clear();
    recent = [];
    postSearch = false;
    postQuery.clear();
    feed.reset();
    helpdesk.reset();
    maintenance.reset();
    for (final l in _loaders) {
      l.reset();
    }
    permissions.reset();
    financialYears = null;
    financialYearsErr = null;
  }

  final ol = OtpFlow(), rs = OtpFlow();
  /// Each tab's scroll position, kept while it is swiped away.
  final scrolls = {for (final v in ['home', 'community', 'profile', 'settings']) v: ScrollController()};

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
    later(ms, () {
      busy = false;
      notifyListeners();
      next();
    });
  }

  /// Shows the loader while [f] runs.
  Future<T> busyWhile<T>(Future<T> Function() f) async {
    busy = true;
    notifyListeners();
    try {
      return await f();
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Register's Continue: find the society, keep it, wear its brand, then go to its sign-in.
  Future<void> connect() async {
    if (busy) return; // a second tap while the first lookup runs
    final v = reg.text.trim();
    setRegErr(regNoError(v));
    if (regErr != null) return;
    final ClientConfig c;
    ClientSettings? fresh; // null: the server could not be asked
    try {
      c = await busyWhile(() async {
        final c = await logos.attach(await connectClient(tenants, v));
        try {
          fresh = await settingsRepo.fetch(c);
        } catch (e) {
          debugPrint('Client settings not fetched, using the saved ones: $e');
        }
        return c;
      });
    } on TenantException catch (e) {
      return setRegErr(e.error.message);
    } catch (e) {
      return setRegErr(TenantError.network.message); // timeouts, no connection
    }
    client = c;
    // No answer: what was saved for this society, else password only (never saved as if the server had said it).
    settings = fresh ?? await clients.savedSettings(c) ?? ClientSettings.passwordOnly;
    await _keep(clients.saveClient(c));
    final st = fresh;
    if (st != null) await _keep(clients.saveSettings(c, st));
    await brand.select(c.brand);
    toast('Connected to ${c.name}'); // the router moves to Login now that there is a society
  }

  /// Loads the society's buildings for the sign-in screen (a no-op while loading, or once loaded unless [retry]). A
  /// failure or an empty list is shown there with Retry.
  Future<void> loadBuildings({bool retry = false}) async {
    final c = client;
    if (c == null || buildingsLoading || (buildings != null && !retry)) return;
    buildingsLoading = true;
    buildingsErr = null;
    notifyListeners();
    try {
      final list = await buildingRepo.fetch(c);
      if (client != c) return;
      String? saved;
      try {
        saved = await clients.building(c);
      } catch (_) {}
      buildings = list;
      building = list.where((b) => b.id == saved).firstOrNull ?? (list.length == 1 ? list.first : null);
    } catch (e) {
      debugPrint('Buildings not loaded: $e');
      if (client == c) buildingsErr = e is BuildingsException && e.reason.startsWith('HTTP 4') ? 'We couldn’t load the buildings' : TenantError.network.message;
    } finally {
      buildingsLoading = false;
      notifyListeners();
    }
  }

  /// Loads the years the resident can switch between (a no-op while loading, or once loaded unless [retry]).
  Future<void> loadFinancialYears({bool retry = false}) async {
    final c = client, x = me;
    if (c == null || financialYearsLoading || (financialYears != null && !retry)) return;
    if (x == null) {
      financialYears = const []; // a demo server's session has no year of its own to list
      notifyListeners();
      return;
    }
    financialYearsLoading = true;
    financialYearsErr = null;
    notifyListeners();
    try {
      final list = [...await financialYearRepo.fetch(c, x)];
      if (client != c || me == null) return;
      final id = x.financialYearId;
      if (id != null && !list.any((y) => y.id == id)) list.insert(0, FinancialYear(id: id, label: x.financialYearLabel ?? id));
      financialYears = list;
    } catch (e) {
      debugPrint('Financial years not loaded: $e');
      if (client == c) financialYearsErr = 'We couldn’t load the financial years';
    } finally {
      financialYearsLoading = false;
      notifyListeners();
    }
  }

  /// Looks at [y] from now on: the session's context moves to it and is saved (so [ClientApiClient] sends the new year
  /// on every call), then [contextChanges] tells the data to load again, and a toast says what is shown.
  Future<void> switchFinancialYear(FinancialYear y) async {
    final c = client, s = session, x = s?.context;
    if (c == null || s == null || x == null || x.financialYearId == y.id) return;
    final moved = x.withFinancialYear(y.id, y.label);
    session = Session(accessToken: s.accessToken, refreshToken: s.refreshToken, expiresAt: s.expiresAt, context: moved);
    notifyListeners();
    await _keep(clients.saveSession(c, session!));
    if (_contextChanges.isClosed) return;
    _contextChanges.add(moved);
    toast('Showing data for ${y.label}');
  }

  /// What Sign in says while no building is chosen.
  static const pickBuilding = 'Select your building';

  /// The resident's choice in the Building field, remembered for this society.
  void selectBuilding(Building b) {
    final c = client;
    if (c == null || building == b) return;
    building = b;
    if (loginErr == pickBuilding) loginErr = null;
    notifyListeners();
    _keep(clients.saveBuilding(c, b.id)).ignore();
  }

  /// Startup work behind the splash: check the saved society with the ERP again, refresh its settings (the saved
  /// ones stay if this fails), and check an open session with the server (a locked one is checked after the fingerprint).
  Future<void> startup() async {
    bioAvailable = await bio.available();
    final c = client;
    if (c == null) return;
    recheckClient().ignore();
    await permissions.restore(); // the saved modules are there when the splash goes
    if (!locked && session != null) checkSession().then((ok) => ok ? permissions.load() : null).ignore();
    await refreshSettings();
  }

  /// Pull to refresh, on every screen: [screen] (that screen's own data, throwing when it cannot be had), the resident's
  /// modules and, alongside, the society and its settings (quiet: they keep what they have when they cannot answer, so the
  /// spinner does not wait for them). A light tap when done; a toast when something could not be had.
  Future<void> refreshAll([Future<void> Function()? screen]) async {
    var ok = true;
    recheckClient().ignore();
    refreshSettings().ignore();
    Future<void> run(Future<void> Function() f) => f().catchError((Object e) {
          ok = false;
        });
    await Future.wait([
      if (screen != null) run(screen),
      permissions.load(),
    ]);
    if (permissions.failed) ok = false;
    HapticFeedback.lightImpact().ignore();
    if (!ok) toast('Couldn’t refresh · Try again');
  }

  /// Asks the server for the society's settings (how residents may sign in) again, quietly: the saved ones stay when it
  /// cannot answer. At start and on resume, with the society check. One at a time: a second call gets the one running.
  Future<void> refreshSettings() => _refreshing ??= _refreshSettings().whenComplete(() => _refreshing = null);
  Future<void>? _refreshing;

  Future<void> _refreshSettings() async {
    final c = client;
    if (c == null) return;
    try {
      final st = await settingsRepo.fetch(c);
      if (client != c) return; // left meanwhile
      settings = st;
      await _keep(clients.saveSettings(c, st));
      notifyListeners();
    } catch (e) {
      debugPrint('Client settings not refreshed: $e');
    }
  }

  /// Asks the ERP about the saved society again, quietly: its name or logo may have changed. Offline (or an app
  /// token the ERP refuses) keeps what is saved; a society the ERP no longer has, or has switched off, is left.
  /// One at a time (start, resume and a retry can overlap): a second call gets the check already running.
  Future<void> recheckClient() => _rechecking ??= _recheckClient().whenComplete(() => _rechecking = null);
  Future<void>? _rechecking;

  Future<void> _recheckClient() async {
    final c = client;
    if (c == null) return;
    ClientConfig fresh;
    try {
      fresh = await connectClient(tenants, c.regNo);
    } on TenantException catch (e) {
      if (client != c || e.error == TenantError.network || e.error == TenantError.update) return;
      await leave();
      return setRegErr(e.error.message);
    } catch (e) {
      return;
    }
    if (client != c) return;
    fresh = await logos.attach(fresh); // the same logo_path is already on the phone: no download
    if (client != c) return;
    final old = client!;
    client = fresh;
    await _keep(clients.saveClient(fresh));
    await brand.select(fresh.brand);
    if (old.logoFile != fresh.logoFile) await brand.forget(old.brand); // a new logo: the old one's colours go
    if (fresh.logoFile == null && old.logoFile != null) await logos.clear(c.clientId); // no logo any more
    if (old.upiId != fresh.upiId || old.upiMcc != fresh.upiMcc || old.payeeName != fresh.payeeName || old.name != fresh.name) maintenance.reloadConfig(); // UPI follows the society's answer
    notifyListeners();
    if (old.mobileToken != fresh.mobileToken) {
      // The settings call may have gone out with the old token (or none): ask again with this one.
      await _refreshing;
      refreshSettings().ignore();
      loadBuildings().ignore(); // asked without a token before: only if there are none yet
    }
  }

  /// Signs in to the connected society with [f] (password, OTP or SSO): keeps the tokens with it and opens Home.
  /// Returns why it failed, or null.
  Future<AuthError?> signIn(Future<Session> Function(ClientConfig c) f, {String? username}) async {
    final c = client;
    if (busy) return null;
    if (c == null) return null; // no society: the router has sent the resident to Register
    try {
      final s = await busyWhile(() => f(c));
      session = s;
      loginPw.clear();
      loginErr = null;
      notifyListeners(); // the router opens Home
      await _keep(clients.saveSession(c, s));
      permissions.load().ignore(); // right after sign-in: Home shows what this resident may use
      if (username != null && username.isNotEmpty) await _keep(clients.saveUser(c, username));
      _offerBiometric(c).ignore();
      return null;
    } on AuthException catch (e) {
      _authDetail = e.detail;
      return e.error;
    } catch (e) {
      return AuthError.network;
    }
  }

  String? _authDetail;

  /// What to tell the resident for [e]: the server's own words when it gave them.
  String authMessage(AuthError e) => e == AuthError.rejected ? (_authDetail ?? e.message) : e.message;

  /// After the first sign-in: offer biometric unlock once, if the phone can do it.
  Future<void> _offerBiometric(ClientConfig c) async {
    bioAvailable = await bio.available();
    if (bioOn || !bioAvailable) return;
    String? asked;
    try {
      asked = await clients.bio(c);
    } catch (_) {}
    if (asked != null || client != c) return; // asked before: Settings has the switch
    bioOffer = true;
    notifyListeners();
  }

  /// Turns biometric unlock on after one successful check. False if the check did not pass.
  Future<bool> enableBio() async {
    final c = client;
    if (c == null) return false;
    if (await bio.authenticate('Confirm it’s you to turn on biometric login') != BioOutcome.success) return false;
    bioOn = true;
    await _keep(clients.saveBio(c, true));
    await bio.createKey(c.clientId);
    notifyListeners();
    return true;
  }

  /// "Not now", or the Settings switch turned off.
  Future<void> disableBio() async {
    final c = client;
    bioOn = false;
    notifyListeners();
    if (c == null) return;
    await _keep(clients.saveBio(c, false));
    await bio.deleteKey(c.clientId);
  }

  /// Asks the society's server whether the saved session still stands, and renews it, so a resident who opens the app
  /// daily never meets an expired session. Only the server refusing it (deactivated, role changed, signed out, token
  /// invalid) asks for the password again; offline, a timeout or a server error keeps the saved session and tries again
  /// after [retryAfter]. False when the session ended.
  Future<bool> checkSession() async {
    final c = client, s = session;
    if (c == null || s == null) return true;
    _retry?.cancel();
    try {
      final fresh = await auth.refresh(c, s);
      if (client != c || session != s) return true; // left or signed in again meanwhile
      session = fresh;
      await _keep(clients.saveSession(c, fresh));
      return true;
    } catch (e) {
      if (client != c || session != s) return true;
      if (e is AuthException && e.error == AuthError.sessionEnded) {
        await usePassword(message: e.error.message);
        return false;
      }
      debugPrint('Session not checked, trying again later: $e');
      _retry = Timer(retryAfter, () => checkSession().ignore());
      return true;
    }
  }

  /// The lock screen's check: fingerprint / face (the prompt also offers the phone's PIN / pattern), or with [pin] the
  /// phone's PIN / pattern screen alone. Passed: Home at once, the session checked with the server in the background.
  /// Not passed: the lock screen stays, with "Try again" and "Use phone PIN"; only "Use password instead" signs out.
  /// A changed set of fingerprints / faces turns the feature off and asks for the password (someone else's finger
  /// may have been added).
  Future<void> unlock({bool pin = false}) async {
    final c = client;
    if (!locked || _unlocking || c == null) return;
    _unlocking = true;
    try {
      if (await bio.changed(c.clientId)) {
        await disableBio();
        await usePassword(message: 'Fingerprints or face changed on this phone. Sign in with your password, then turn biometric unlock on again in Settings.');
        return;
      }
      final r = pin ? await bio.devicePin('Sign in to ${c.name}') : await bio.authenticate('Sign in to ${c.name}');
      if (!locked || client != c) return; // "Use password instead" meanwhile
      if (r != BioOutcome.success) {
        lockMsg = switch (r) {
          BioOutcome.lockedOut => 'Too many tries. Use your phone PIN, or wait a moment and try again.',
          BioOutcome.lockedOutLong => 'Fingerprint and face are locked for now. Use your phone PIN.',
          BioOutcome.unavailable when pin => 'This phone has no screen lock. Try your fingerprint or face again.',
          BioOutcome.unavailable => 'Fingerprint or face isn’t available right now. Use your phone PIN.',
          _ => 'Not unlocked. Try again, or use your phone PIN.',
        };
        notifyListeners();
        return;
      }
      locked = false;
      lockMsg = null;
      notifyListeners();
      checkSession().then((ok) => ok ? permissions.load() : null).ignore(); // a slow or offline server never holds up Home
    } finally {
      _unlocking = false;
      _checkEnded = DateTime.now();
    }
  }

  /// Settings > Sign out: ends the resident on this phone (user token, context, biometric unlock, username) and shows
  /// Login for the same society. The server has no logout call yet, so its token simply expires there.
  Future<void> signOut() async {
    final c = client;
    if (c == null) return;
    bioOn = false;
    await usePassword();
    loginId.clear();
    loginPw.clear();
    loginErr = null;
    ol.reset();
    rs.reset();
    await _keep(clients.signOut(c));
    await bio.deleteKey(c.clientId);
    notifyListeners();
  }

  /// "Use password instead": end this session; the login screen has the username filled in.
  Future<void> usePassword({String? message}) async {
    final c = client, s = session;
    locked = false;
    lockMsg = null;
    session = null;
    _dropPersonal();
    if (c != null) {
      if (s != null) auth.logout(c, s).ignore(); // best effort, as in leave()
      await _keep(clients.dropSession(c));
      String? u;
      try {
        u = await clients.user(c);
      } catch (_) {}
      loginId.text = u ?? '';
    }
    loginErr = message;
    notifyListeners(); // the router moves to Login now that there is no session
  }

  /// In Recents, or paused for another app or Home (not under the notification shade): covered in the brand's colour.
  bool away = false;
  void setAway(bool v) {
    if (away == v) return;
    away = v;
    notifyListeners();
  }

  /// App lifecycle: back from the background after [lockAfter], a signed-in app with biometrics locks again.
  void lifecycle(AppLifecycleState st) {
    if (st == AppLifecycleState.hidden || st == AppLifecycleState.paused) {
      _bgAt ??= DateTime.now();
      permissions.pause();
    } else if (st == AppLifecycleState.resumed) {
      final at = _bgAt;
      _bgAt = null;
      if (at != null) {
        // Back from the background: a new logo, a switched-off society or other sign-in methods show.
        recheckClient().ignore();
        refreshSettings().ignore();
        final s = session;
        if (s != null && !s.valid) {
          usePassword(message: AuthError.sessionEnded.message).ignore(); // expired while away, biometrics or not
        }
      }
      if (session?.valid == true && !locked) permissions.resume(); // every time: the modules may have changed while away
      if (at != null && bioOn && session != null && !locked && DateTime.now().difference(at) >= lockAfter) {
        locked = true;
        lockMsg = null;
        notifyListeners();
        later(300, unlock);
      }
    }
  }

  /// "Change society" and Sign out: forget this society's tokens, biometric setting and the society; back to Infrasure and Register.
  Future<void> leave() async {
    final c = client, s = session;
    client = null;
    session = null;
    bioOn = false;
    hideRecents = false;
    away = false;
    setHideRecents(false).ignore();
    locked = false;
    lockMsg = null;
    settings = null;
    buildings = null;
    buildingsErr = null;
    building = null;
    _dropPersonal();
    reg.clear();
    regErr = null;
    loginId.clear();
    loginPw.clear();
    loginErr = null;
    ol.reset();
    rs.reset();
    if (c != null) {
      if (s != null) auth.logout(c, s).ignore(); // best effort: the tokens go from this phone either way
      await clients.forget(c);
      await bio.deleteKey(c.clientId);
      await logos.clear(c.clientId);
      disableShortcut(c.clientId).ignore();
    }
    await brand.select(infrasure);
    if (c != null) await brand.forget(c.brand); // its logo's colours go with it
    notifyListeners(); // the router moves to Register
  }

  /// Saves to secure storage; if the keystore fails, the app carries on for this run (next launch asks again).
  Future<void> _keep(Future<void> save) async {
    try {
      await save;
    } catch (e) {
      debugPrint('Secure storage write failed: $e');
    }
  }

  void setLoginErr(String? v) {
    if (loginErr == v) return;
    loginErr = v;
    notifyListeners();
  }

  /// `setTimeout`, cancelled if the app state goes away first.
  void later(int ms, VoidCallback f) {
    late final Timer t;
    t = Timer(Duration(milliseconds: ms), () {
      _timers.remove(t);
      f();
    });
    _timers.add(t);
  }

  void endSplash() {
    splash = false;
    notifyListeners();
    if (locked) later(500, unlock); // the fingerprint prompt opens by itself once the splash has gone
  }

  /// Asks the society's server again about [bill]'s waiting payment: confirmed there, or still not.
  Future<void> checkPayment(Bill bill) async {
    await maintenance.load(refresh: true);
    final b = maintenance.bills?.where((x) => x.id == bill.id).firstOrNull;
    toast(maintenance.err != null || b == null
        ? 'We couldn’t check right now. Try again.'
        : b.isPaid
            ? 'Payment confirmed'
            : b.isProcessing
                ? 'Not confirmed yet. Check again in a few minutes.'
                : 'No payment found. You can pay again.');
  }

  /// A `tr` for a new UPI attempt at [bill], never one this phone has made before.
  Future<String> newUpiRef(Bill bill) async {
    final c = client;
    final used = c == null ? <String>{} : {for (final l in (await clients.upiAttempts(c)).values) for (final a in l) '${a['tr']}'};
    return newBillRef(bill.id, used: used);
  }

  /// Keeps the attempt [tr] at [bill] on this phone (its time, amount and UPI app the first time; its [result] later), to
  /// check the payment with the backend later. A failure to save is not the payment's.
  Future<void> saveUpiAttempt(Bill bill, String tr, {String? app, String? result}) async {
    final c = client;
    if (c == null) return;
    try {
      await clients.saveUpiAttempt(c, bill.id, {
        'tr': tr,
        if (app != null) ...{'at': DateTime.now().toIso8601String(), 'amount': bill.amount, 'app': app, 'result': 'started'},
        'result': ?result,
      });
    } catch (e) {
      debugPrint('UPI attempt not saved: ${e.runtimeType}');
    }
  }

  /// What a UPI app reported for [bill] ([ref] is the app's transaction ref). Failures change nothing.
  void upiResult(Bill bill, String app, String ref, UpiResult r) {
    if (r.status == UpiStatus.failed) return;
    recordPayment(bill, via: app, ref: ref, bankRef: r.approvalRef ?? r.txnId, pending: r.status == UpiStatus.pending);
  }

  /// [bill] paid (or waiting for the bank to confirm) through [via]: it moves to Paid (or stays under Pending, not to be
  /// paid twice) with its reference, and the server is told.
  // TODO(payments): mark a bill paid only after the backend verifies the payment (gateway callback / bank); see UpiChannel.
  void recordPayment(Bill bill, {required String via, required String ref, String? bankRef, bool pending = false}) {
    maintenance.markPaid(bill, BillPayment(paidAt: DateTime.now(), method: via, reference: ref, bankRef: bankRef, confirmed: !pending));
    toast(pending ? 'Payment pending — we’ll update once confirmed' : '${rupees(bill.amount)} paid to $clientName via $via');
  }

  void readNotification(int id) {
    if (_read.add(id)) notifyListeners();
  }

  void readAllNotifications() {
    _read.addAll(unread);
    notifyListeners();
  }

  void sync(String time) {
    synced = 'Last synced at $time';
    notifyListeners();
    toast('All synced');
  }

  void setRegErr(String? v) {
    if (regErr == v) return;
    regErr = v;
    notifyListeners();
  }

  @override
  void dispose() {
    clients.onForbidden = null;
    _toastTimer?.cancel();
    _retry?.cancel();
    _contextSub?.cancel();
    _contextChanges.close();
    for (final t in _timers) {
      t.cancel();
    }
    brand.dispose();
    feed.dispose();
    helpdesk.dispose();
    maintenance.dispose();
    for (final l in _loaders) {
      l.dispose();
    }
    permissions.dispose();
    reg.dispose();
    postQuery.dispose();
    loginId.dispose();
    loginPw.dispose();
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

/// The connected society for every screen, all from the ERP's ClientConfig: its name here; its logo ([BrandLogo]) and
/// colours (`context.tokens`) through [BrandScope], from the same config. With none, Infrasure's. Screens never name a
/// society themselves.
abstract final class ClientScope {
  static ClientConfig? of(BuildContext context) => AppScope.of(context).client;
  static String nameOf(BuildContext context) => AppScope.of(context).clientName;
}

/// `mask()` from the HTML: "ab***@mail.com" or a generic phrase.
String maskContact(String v) {
  final i = v.indexOf('@');
  return i > 0 ? '${v.substring(0, i < 2 ? i : 2)}***${v.substring(i)}' : 'your registered contact';
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';

import 'app/app.dart';
import 'app/app_state.dart';
import 'core/config/env.dart';
import 'core/network/erp_api_client.dart';
import 'tenant/auth.dart';
import 'tenant/launcher_icon.dart';
import 'tenant/settings.dart';
import 'tenant/store.dart';
import 'tenant/tenants.dart';
import 'theme/brand.dart';

Future<void> main() async {
  Env.check(); // debug: stops here, saying how, if built without env/erp.json
  final binding = WidgetsFlutterBinding.ensureInitialized();
  // The native splash stays up until SplashOverlay's image is ready to paint.
  FlutterNativeSplash.preserve(widgetsBinding: binding);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]); // turning the phone keeps the app upright
  // The saved society, its session and its brand's cached colours, so the first frame is already right:
  // Home when signed in, Login with only a society, else Register.
  final brand = await BrandController.load();
  final clients = ClientStore(const DeviceStore());
  await MockAuthRepository.restore(const DeviceStore()); // the demo server's records survive a restart
  final (client, session, settings) = await clients.load();
  brand.brand = client?.brand ?? infrasure;
  var bioOn = false; // biometric unlock: with a session, the app opens behind the lock screen
  var hideRecents = false;
  if (client != null) {
    try {
      bioOn = await clients.bio(client) == 'on';
      hideRecents = await clients.hideRecents(client);
    } catch (_) {}
  }
  setHideRecents(hideRecents).ignore(); // the phone's copy of the choice follows the society's
  runApp(CommunityApp(state: AppState(tenants: HttpTenantRepository(ErpApiClient()), settingsRepo: HttpClientSettingsRepository(), brand: brand, clients: clients, client: client, session: session, settings: settings, bioOn: bioOn, hideRecents: hideRecents)));
  brand.ensure(brand.brand); // first launch: read the logo's colours, off the UI isolate
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';

import 'app/app.dart';
import 'theme/brand.dart';

Future<void> main() async {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  // The native splash stays up until SplashOverlay's image is ready to paint.
  FlutterNativeSplash.preserve(widgetsBinding: binding);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  // The saved brand and its cached colours, so the first frame already wears them.
  final brand = await BrandController.load();
  runApp(CommunityApp(brand: brand));
  brand.warm(); // first launch: read the logos' colours, off the UI isolate
}

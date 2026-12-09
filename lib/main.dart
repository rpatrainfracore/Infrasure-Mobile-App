import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';

import 'app/app.dart';

void main() {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  // The native splash stays up until SplashOverlay's image is ready to paint.
  FlutterNativeSplash.preserve(widgetsBinding: binding);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(const CommunityApp());
}

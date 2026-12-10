import 'package:flutter/services.dart';

import 'client.dart';

// Note: per-society launcher icons here are activity-aliases in one APK, fine for a demo. In production, a
// white-label build per client (own app ID, icon and store listing) is the better way.

/// The launcher icon for a society: its own when the APK has one, else Infrasure's.
String launcherIconFor(ClientConfig? c) => switch (c?.clientId) {
      'greenmeadows' => 'GreenMeadows',
      'lakeview' => 'Lakeview',
      _ => 'Infrasure',
    };

/// Asks Android to show [c]'s launcher icon; it switches when the app next goes to the background.
Future<void> setLauncherIcon(ClientConfig? c) async {
  try {
    await const MethodChannel('infrasure/launcher').invokeMethod<void>('setLauncherIcon', {'brand': launcherIconFor(c)});
  } catch (e) {
    // Not Android, or a test: the icon simply stays.
  }
}

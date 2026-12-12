import 'package:flutter/services.dart';

import 'client.dart';

// Note: per-society launcher icons here are activity-aliases in one APK, fine for a demo. In production, a
// white-label build per client (own app ID, icon and store listing) is the better way.

/// The launcher icon for a society: its own when the APK has one (the bundled demo brands), else Infrasure's.
/// Societies from the live ERP always keep the Infrasure icon: an icon cannot be added to an installed APK.
String launcherIconFor(ClientConfig? c) => switch (c?.clientId) {
      'greenmeadows' => 'GreenMeadows',
      'lakeview' => 'Lakeview',
      _ => 'Infrasure',
    };

/// Android says when the app goes to Recents, another app or Home, and when it is back; not for the notification shade.
void onAway(void Function(bool away) f) => const MethodChannel('infrasure/launcher').setMethodCallHandler((call) async {
      if (call.method == 'away') f(call.arguments == true);
    });

/// The colour of the app's card in Recents (Android 13+), in place of its content.
Future<void> setRecentsColor(Color c) async {
  try {
    await const MethodChannel('infrasure/launcher').invokeMethod<void>('setRecentsColor', {'color': c.toARGB32()});
  } catch (e) {
    // Not Android, or a test.
  }
}

/// Asks Android to show [c]'s launcher icon; it switches when the app next goes to the background.
Future<void> setLauncherIcon(ClientConfig? c) async {
  try {
    await const MethodChannel('infrasure/launcher').invokeMethod<void>('setLauncherIcon', {'brand': launcherIconFor(c)});
  } catch (e) {
    // Not Android, or a test: the icon simply stays.
  }
}

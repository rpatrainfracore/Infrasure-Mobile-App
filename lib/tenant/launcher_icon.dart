import 'package:flutter/services.dart';

import 'client.dart';

// Note: per-society launcher icons here are activity-aliases in one APK, fine for a demo. In production, a
// white-label build per client (own app ID, icon and store listing) is the better way.

/// Societies whose launcher icon is in this APK: clientId -> its activity-alias (`.Launcher<Alias>` in the manifest).
/// An installed APK cannot gain icons, so any other society keeps Infrasure's and is offered a home-screen shortcut.
//
// To bundle a new society's icon:
//  1. Save its logo as assets/branding/clients/<clientId>.png (download logo_url once).
//  2. python tool/make_launcher_icon.py <key> assets/branding/clients/<clientId>.png  (key: lower case, e.g. dhruvi)
//  3. In AndroidManifest.xml, copy an activity-alias: android:name=".Launcher<Alias>", android:enabled="false",
//     android:icon="@mipmap/ic_launcher_<key>", android:label="<short name>".
//  4. Add '<clientId>': '<Alias>' below. MainActivity finds the aliases in the manifest by itself.
const bundledLauncherIcons = {
  'greenmeadows': 'GreenMeadows', // demo
  'lakeview': 'Lakeview', // demo
  '1004': 'Dhruvi', // Infracore Technologies (Dhruvi)
};

/// The launcher icon for a society: its own when the APK has one, else Infrasure's.
String launcherIconFor(ClientConfig? c) => bundledLauncherIcons[c?.clientId] ?? 'Infrasure';

/// Asks the launcher to pin a shortcut to the app with [c]'s downloaded logo. False when the launcher cannot, or the
/// logo is missing.
Future<bool> pinShortcut(ClientConfig c) async {
  final logo = c.logoFile;
  if (logo == null) return false;
  try {
    return await const MethodChannel('infrasure/launcher').invokeMethod<bool>('pinShortcut', {'id': c.clientId, 'label': c.name, 'logo': logo}) ?? false;
  } catch (e) {
    return false; // not Android, or a test
  }
}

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

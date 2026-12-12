import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'client.dart';
import 'client_icons.g.dart';

// Home-screen icon: Infrasure's, or the connected client's when this APK has one baked in from that client's current ERP
// logo. Android cannot make a launcher icon from an image downloaded at run time, so tool/sync_client_icons.py makes
// them at build time (activity-aliases + lib/tenant/client_icons.g.dart) from the same logo_url the app shows inside.
// The icon is used only while the ERP's logo_path still equals the one it was made from; a client who changed their
// logo keeps Infrasure's icon until the APK is rebuilt, so the home icon never disagrees with the logo in the app.
// MainActivity applies a change only while the app is in the background (switching in front can end the task).

/// A client's launcher icon baked into this APK: its activity-alias, the ERP `logo_path` it was made from, and its label.
class ClientIcon {
  const ClientIcon(this.alias, this.logoPath, this.label);
  final String alias, logoPath, label; // label: the name under the icon (also its string resource)
}

/// The alias to show for [c]: its baked-in icon while that was made from the ERP's current logo; null (Infrasure's
/// icon) with no client, no icon for it, or an icon made from an older logo.
String? launcherAliasFor(ClientConfig? c, [Map<String, ClientIcon> icons = clientIcons]) {
  final icon = c == null ? null : icons[c.clientId];
  if (c == null || icon == null) return null;
  if (c.logoPath != icon.logoPath) {
    debugPrint('Home-screen icon is outdated for this society: rebuild the APK (python tool/sync_client_icons.py)');
    return null;
  }
  return icon.alias;
}

/// Tells Android which launcher icon to show ([alias] null: Infrasure's); it switches when the app goes to the background.
Future<void> setLauncherIcon(String? alias) async {
  try {
    await const MethodChannel('infrasure/launcher').invokeMethod<void>('setLauncherIcon', {'alias': alias});
  } catch (e) {
    // Not Android, or a test.
  }
}

/// The "Add (society) to your home screen?" offer. Off: a shortcut in the society's logo beside the Infrasure app icon
/// confuses which one is the app.
const offerHomeShortcut = false;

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

/// Turns off [clientId]'s pinned home-screen shortcut, if one was made (leaving that society): tapping it says to
/// sign in again in Infrasure.
Future<void> disableShortcut(String clientId) async {
  try {
    await const MethodChannel('infrasure/launcher').invokeMethod<void>('disableShortcut', {'id': clientId});
  } catch (e) {
    // Not Android, or a test.
  }
}

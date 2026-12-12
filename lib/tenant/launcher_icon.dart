import 'package:flutter/services.dart';

import 'client.dart';

// The home-screen icon is always Infrasure's: MainActivity keeps the Infrasure launcher entry on and switches off the
// old per-society ones. A society shows its logo only inside the app (its ERP logo_url). A society's own icon belongs
// in a white-label build (own app ID, icon and store listing), not in this APK.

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

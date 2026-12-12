import 'package:flutter/services.dart';


// The home-screen icon is always Infrasure's: MainActivity keeps the Infrasure launcher entry on and switches off the
// old per-society ones. A society shows its logo only inside the app (its ERP logo_url). A society's own icon belongs
// in a white-label build (own app ID, icon and store listing), not in this APK.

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

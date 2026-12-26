import 'package:url_launcher/url_launcher.dart';

/// Opens [uri] in the phone's own app (dialer, mail). False when no app can.
Future<bool> openUri(Uri uri) async {
  try {
    return await launchUrl(uri);
  } catch (_) {
    return false;
  }
}

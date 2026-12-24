import 'package:share_plus/share_plus.dart';

/// Hands [text] to the phone's share sheet.
Future<void> shareText(String text, {String? subject}) async {
  await SharePlus.instance.share(ShareParams(text: text, subject: subject));
}

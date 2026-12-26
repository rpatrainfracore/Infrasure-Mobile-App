import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';

/// Hands [text] to the phone's share sheet.
Future<void> shareText(String text, {String? subject}) async {
  await SharePlus.instance.share(ShareParams(text: text, subject: subject));
}

/// Hands a file (its [bytes], [name] and [mime] type) to the phone's share sheet.
Future<void> shareFile(List<int> bytes, String name, String mime) async {
  await SharePlus.instance.share(ShareParams(files: [XFile.fromData(Uint8List.fromList(bytes), mimeType: mime, name: name)], fileNameOverrides: [name]));
}

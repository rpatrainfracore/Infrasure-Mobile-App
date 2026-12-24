import 'package:image_picker/image_picker.dart';

enum PhotoFrom { camera, gallery }

/// Photos from the phone's camera or gallery. What comes back is a file path, already shrunk for upload.
abstract class PhotoPicker {
  /// Up to [max] photos (the camera gives one); none if the resident backs out. Throws if the phone refuses (no permission).
  Future<List<String>> pick(PhotoFrom from, {required int max});
}

class DevicePhotoPicker implements PhotoPicker {
  const DevicePhotoPicker();

  // Compressed here, before upload: the long side at most 1600 px, JPEG quality 80 (a phone photo of 4-8 MB becomes a few hundred KB).
  static const _side = 1600.0, _quality = 80;

  @override
  Future<List<String>> pick(PhotoFrom from, {required int max}) async {
    final p = ImagePicker();
    if (max < 1) return const [];
    if (from == PhotoFrom.camera || max == 1) {
      final f = await p.pickImage(source: from == PhotoFrom.camera ? ImageSource.camera : ImageSource.gallery, maxWidth: _side, maxHeight: _side, imageQuality: _quality);
      return [?f?.path];
    }
    final fs = await p.pickMultiImage(maxWidth: _side, maxHeight: _side, imageQuality: _quality, limit: max);
    return [for (final f in fs.take(max)) f.path];
  }
}

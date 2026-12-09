import 'dart:typed_data';
import 'dart:ui' as ui;

abstract final class ProfileImageValidation {
  static const maxBytes = 5 * 1024 * 1024;
  static const maxDimension = 512;
}

/// Validates actual image data and stores a small, normalized PNG.
Future<Uint8List> normalizeProfileImage(Uint8List bytes) async {
  if (bytes.isEmpty || bytes.length > ProfileImageValidation.maxBytes) {
    throw const FormatException('Photo must be smaller than 5 MB.');
  }
  if (!_isSupportedImage(bytes)) {
    throw const FormatException('Choose a JPEG, PNG, or WebP image.');
  }

  ui.Codec? codec;
  ui.Image? image;
  try {
    codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: ProfileImageValidation.maxDimension,
      targetHeight: ProfileImageValidation.maxDimension,
    );
    image = (await codec.getNextFrame()).image;
    final normalized = await image.toByteData(format: ui.ImageByteFormat.png);
    if (normalized == null ||
        normalized.lengthInBytes > ProfileImageValidation.maxBytes) {
      throw const FormatException('The selected image could not be processed.');
    }
    return normalized.buffer.asUint8List(
      normalized.offsetInBytes,
      normalized.lengthInBytes,
    );
  } on FormatException {
    rethrow;
  } catch (_) {
    throw const FormatException('Choose a readable JPEG, PNG, or WebP image.');
  } finally {
    image?.dispose();
    codec?.dispose();
  }
}

bool _isSupportedImage(Uint8List bytes) {
  bool startsWith(List<int> signature) =>
      bytes.length >= signature.length &&
      signature.indexed.every((entry) => bytes[entry.$1] == entry.$2);

  final png = startsWith(const [137, 80, 78, 71, 13, 10, 26, 10]);
  final jpeg = startsWith(const [0xff, 0xd8, 0xff]);
  final webp =
      bytes.length >= 12 &&
      String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
      String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP';
  return png || jpeg || webp;
}

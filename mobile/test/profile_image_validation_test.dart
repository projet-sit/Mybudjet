import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:mybudget/services/profile_image_validation.dart';

Future<Uint8List> _validPng() async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawColor(const ui.Color(0xFF2196F3), ui.BlendMode.src);
  final picture = recorder.endRecording();
  final image = await picture.toImage(4, 4);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List();
}

void main() {
  test(
    'rejects non-image content instead of trusting the file extension',
    () async {
      await expectLater(
        normalizeProfileImage(Uint8List.fromList([1, 2, 3, 4])),
        throwsFormatException,
      );
    },
  );

  test('rejects profile photos larger than five megabytes', () async {
    await expectLater(
      normalizeProfileImage(Uint8List(ProfileImageValidation.maxBytes + 1)),
      throwsFormatException,
    );
  });

  test('decodes valid image data and returns a normalized PNG', () async {
    final normalized = await normalizeProfileImage(await _validPng());

    expect(normalized, isNotEmpty);
    expect(normalized.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10]);
  });
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mybudget/services/profile_photo_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'migrates the legacy local photo path to the first signed-in account',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'mybudget-avatar-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final image = File('${directory.path}/avatar.png');
      await image.writeAsBytes([1, 2, 3]);
      SharedPreferences.setMockInitialValues({
        'profile_photo_path': image.path,
      });

      final path = await ProfilePhotoService.instance.currentPath('user-1');

      expect(path, image.path);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('profile_photo_path.user-1'), image.path);
      expect(prefs.containsKey('profile_photo_path'), isFalse);

      expect(await ProfilePhotoService.instance.currentPath('user-2'), isNull);
    },
  );
}

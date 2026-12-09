import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart' show ImageSource;

import 'auth_provider.dart';
import '../services/profile_photo_service.dart';

/// Photo de profil locale du téléphone (chemin du fichier ou null).
class ProfilePhotoController extends AsyncNotifier<String?> {
  @override
  FutureOr<String?> build() {
    final userId = ref.watch(
      authControllerProvider.select((session) => session.value?.user.id),
    );
    if (userId == null) return null;
    return ProfilePhotoService.instance.currentPath(userId);
  }

  Future<void> setFromPick(ImageSource source) async {
    final userId = ref.read(authControllerProvider).value?.user.id;
    if (userId == null) throw StateError('Aucun utilisateur connecté.');
    final path = await ProfilePhotoService.instance.pickAndSave(userId, source);
    if (path != null) {
      state = AsyncData(path);
    }
  }

  Future<void> clear() async {
    final userId = ref.read(authControllerProvider).value?.user.id;
    if (userId != null) await ProfilePhotoService.instance.remove(userId);
    state = const AsyncData(null);
  }
}

final profilePhotoProvider =
    AsyncNotifierProvider<ProfilePhotoController, String?>(ProfilePhotoController.new);

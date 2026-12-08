import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/space_repository.dart';
export '../services/space_repository.dart' show SpacesState;

/// Espace actif de l'utilisateur : `'personal'` | `'enterprise'` | null
/// (jamais choisi).
///
/// La valeur est lue AVANT `runApp` (cf. `main.dart`) et passée en override,
/// sur le même modèle que `onboarding_seen` : aucun clignotement au démarrage
/// et la page de sélection n'apparaît jamais après un choix.
class ActiveSpaceNotifier extends Notifier<String?> {
  ActiveSpaceNotifier([this._initial]);

  final String? _initial;

  static const key = 'active_space';
  static const personal = 'personal';
  static const enterprise = 'enterprise';

  @override
  String? build() {
    // Espace entreprise masqué côté mobile : un ancien choix « enterprise »
    // (restauré au démarrage) bascule automatiquement sur le personnel.
    return _initial == enterprise ? personal : _initial;
  }

  /// Enregistre l'espace choisi (local, immédiat — la synchro serveur est
  /// gérée par `spacesProvider.select`).
  Future<void> set(String space) async {
    state = space;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, space);
  }

  /// Efface le choix local (déconnexion / changement de compte) pour qu'un
  /// autre utilisateur ne récupère jamais l'espace du précédent.
  Future<void> clear() async {
    state = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  }
}

/// Espace actif (null = sélection pas encore faite).
final activeSpaceProvider =
    NotifierProvider<ActiveSpaceNotifier, String?>(ActiveSpaceNotifier.new);

/// État des espaces côté serveur (chargé à la connexion et lors de la
/// sélection). `select` enregistre le choix sur le serveur.
///
/// ATTENTION : en Riverpod 3, `provider.future` ne se termine JAMAIS si le
/// build échoue — on utilise donc toujours des méthodes qui renvoient
/// directement l'état (et ne lèvent pas d'erreur bloquante hors-ligne).
class SpacesNotifier extends AsyncNotifier<SpacesState> {
  @override
  Future<SpacesState> build() async {
    final result = await SpaceRepository.instance.fetch();
    await _reconcileActiveSpace(result);
    return result;
  }

  /// Aligne le choix local sur le dernier espace enregistré côté serveur
  /// (nouvel appareil, autre session). Ne touche à rien hors ligne.
  ///
  /// L'espace entreprise est masqué : un dernier espace « enterprise »
  /// (ancien compte, ancienne version) bascule toujours sur le personnel.
  Future<void> _reconcileActiveSpace(SpacesState result) async {
    final last = result.lastSpace;
    final active = ref.read(activeSpaceProvider);
    if (last == ActiveSpaceNotifier.enterprise ||
        active == ActiveSpaceNotifier.enterprise) {
      if (active != ActiveSpaceNotifier.personal) {
        await ref
            .read(activeSpaceProvider.notifier)
            .set(ActiveSpaceNotifier.personal);
      }
      return;
    }
    if (last != ActiveSpaceNotifier.personal) return;
    if (active == last) return;
    await ref.read(activeSpaceProvider.notifier).set(last!);
  }

  /// Dernier état chargé, ou null si aucun succès (hors ligne au premier
  /// chargement, par exemple).
  SpacesState? get current => state.hasValue ? state.requireValue : null;

  Future<SpacesState> select(String space) async {
    final result = await SpaceRepository.instance.select(space);
    state = AsyncData(result);
    return result;
  }

  /// Recharge l'état (après création du profil entreprise, notamment).
  /// Ne lève jamais : hors ligne, l'état précédent est conservé.
  Future<SpacesState?> refresh() async {
    try {
      final result = await SpaceRepository.instance.fetch();
      state = AsyncData(result);
      await _reconcileActiveSpace(result);
      return result;
    } catch (_) {
      return current;
    }
  }
}

final spacesProvider =
    AsyncNotifierProvider<SpacesNotifier, SpacesState>(SpacesNotifier.new);

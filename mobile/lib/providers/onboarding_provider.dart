import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Indicateur « onboarding déjà vu » (SharedPreferences).
///
/// La valeur est lue AVANT `runApp` (cf. `main.dart`) et passée en override,
/// ce qui évite tout clignotement de l'écran d'onboarding au démarrage.
class OnboardingSeenNotifier extends Notifier<bool> {
  OnboardingSeenNotifier([this._initial = false]);

  final bool _initial;

  static const key = 'onboarding_seen';
  static const versionKey = 'onboarding_version';

  /// Bump when the onboarding screens change enough to show them once again.
  static const currentVersion = 2;

  static bool hasSeenCurrentVersion(SharedPreferences prefs) =>
      prefs.getBool(key) == true &&
      (prefs.getInt(versionKey) ?? 0) >= currentVersion;

  @override
  bool build() => _initial;

  /// Marque l'onboarding comme vu (après « Passer », « Commencer »,
  /// « J'ai déjà un compte »). Idempotent.
  Future<void> markSeen() async {
    if (state) return;
    state = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, true);
    await prefs.setInt(versionKey, currentVersion);
  }
}

/// true = l'utilisateur a vu la version d'onboarding actuellement publiée.
final onboardingSeenProvider = NotifierProvider<OnboardingSeenNotifier, bool>(
  OnboardingSeenNotifier.new,
);

/// Redirection initiale de l'app (onboarding → connexion → accueil).
/// Fonction pure : testée unitairement dans test/onboarding_test.dart.
///
/// Aucun écran `/splash` bloquant : l'ouverture va directement vers
/// l'accueil (si connecté) ou la connexion (sinon).
String? appRedirect({
  required bool onboardingSeen,
  required bool authLoading,
  required bool loggedIn,
  required String location,
}) {
  final isOnboarding = location == '/onboarding';
  final isAuthScreen = location == '/login' ||
      location == '/register' ||
      location == '/verify-email' ||
      location == '/forgot-password';
  final isPrivacy = location == '/privacy-policy';
  final isSplash = location == '/splash';

  // Onboarding pas encore vu : tout mène à l'onboarding.
  if (!onboardingSeen) {
    return isOnboarding ? null : '/onboarding';
  }
  // Onboarding déjà vu : on n'y revient jamais.
  if (isOnboarding) {
    return loggedIn ? '/home' : '/login';
  }
  // L'ancien chemin /splash redirige immédiatement vers l'écran cible.
  if (isSplash) {
    return loggedIn ? '/home' : '/login';
  }
  // Pendant une opération d'auth (connexion / inscription), ne jamais quitter
  // l'écran d'auth ni afficher de splash.
  if (authLoading) {
    return (isAuthScreen || isPrivacy) ? null : (loggedIn ? '/home' : '/login');
  }
  // Connecté : les écrans d'authentification sont interdits.
  if (loggedIn && isAuthScreen) return '/home';
  // Non connecté : tout le reste est protégé (sauf la politique de confidentialité,
  // accessible depuis l'écran d'inscription).
  if (!loggedIn && !isAuthScreen && !isPrivacy) return '/login';

  return null;
}

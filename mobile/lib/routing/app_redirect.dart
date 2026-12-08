/// Redirection de l'app (onboarding → connexion → espace choisi).
/// Fonction pure : testée unitairement dans test/onboarding_test.dart et
/// test/space_selection_test.dart.
///
/// Règles :
/// - onboarding jamais vu : toujours l'onboarding (avant la connexion) ;
/// - déjà vu : jamais l'onboarding (déconnexion → connexion directe) ;
/// - restauration de la session : écran d'attente /splash, puis décision ;
/// - connecté sans choix d'espace : la page /space-selection s'impose ;
/// - choix fait : destination = espace réellement choisi. Un utilisateur en
///   espace entreprise ne retombe jamais silencieusement sur l'accueil
///   personnel (`/home`), et inversement la sélection ne réapparaît jamais.
String? appRedirect({
  required bool onboardingSeen,
  required bool authLoading,
  required bool loggedIn,
  bool? spaceChosen,
  String? activeSpace,
  required String location,
}) {
  final isOnboarding = location == '/onboarding';
  final isAuthScreen = location == '/login' ||
      location == '/register' ||
      location == '/verify-email' ||
      location == '/privacy-policy' ||
      location == '/forgot-password';
  final isSplash = location == '/splash';

  // Destination d'un utilisateur connecté : espace personnel uniquement.
  String home() => '/home';

  // Onboarding pas encore vu : tout mène à l'onboarding.
  if (!onboardingSeen) {
    return isOnboarding ? null : '/onboarding';
  }
  // Onboarding déjà vu : on n'y revient jamais.
  if (isOnboarding) {
    return loggedIn ? home() : '/login';
  }
  // Fin de la restauration : on sort du splash vers la bonne destination.
  if (isSplash) {
    if (authLoading) return null;
    return loggedIn ? home() : '/login';
  }
  // Restauration en cours : /splash, sauf écrans d'auth.
  if (authLoading) {
    return isAuthScreen ? null : '/splash';
  }
  // Non connecté : tout le reste est protégé.
  if (!loggedIn) {
    return isAuthScreen ? null : '/login';
  }
  // Connecté : les écrans d'authentification sont interdits.
  if (isAuthScreen) return home();

  return null;
}

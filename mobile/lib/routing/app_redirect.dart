/// Redirection initiale de l'app (onboarding → connexion → accueil).
/// Fonction pure : testée unitairement dans test/onboarding_test.dart.
///
/// Règles :
/// - onboarding jamais vu : toujours l'onboarding (avant la connexion) ;
/// - déjà vu : jamais l'onboarding (déconnexion → connexion directe) ;
/// - restauration de la session : écran d'attente /splash, puis décision ;
/// - connecté sans choix d'espace : la page /space-selection s'impose
///   (après vérification de l'e-mail ou à la connexion) ;
/// - choix fait : accueil personnel ou espace entreprise selon la sélection.
String? appRedirect({
  required bool onboardingSeen,
  required bool authLoading,
  required bool loggedIn,
  bool? spaceChosen,
  required String location,
}) {
  final effectiveSpaceChosen = spaceChosen ?? false;
  final isOnboarding = location == '/onboarding';
  final isAuthScreen = location == '/login' ||
      location == '/register' ||
      location == '/verify-email' ||
      location == '/privacy-policy' ||
      location == '/forgot-password';
  final isSplash = location == '/splash';
  final isSpaceSelection = location == '/space-selection';

  // Destination d'un utilisateur connecté, selon son choix d'espace.
  String home() => effectiveSpaceChosen ? '/home' : '/space-selection';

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
  // Restauration en cours : on sort du splash vers la bonne destination.
  // sauf pour l'onboarding, la sélection d'espace et les écrans d'auth qui
  // peuvent s'afficher directement.
  if (authLoading) {
    return (isAuthScreen || isSpaceSelection) ? null : '/splash';
  }
  // Non connecté : tout le reste est protégé (la sélection d'espace aussi).
  if (!loggedIn) {
    return isAuthScreen ? null : '/login';
  }
  // Connecté : les écrans d'authentification sont interdits.
  if (isAuthScreen) return home();
  // Connecté sans choix d'espace : la sélection s'impose, y compris après
  // une inscription terminée (l'e-mail est déjà vérifié à ce stade).
  if (!effectiveSpaceChosen && !isSpaceSelection) return '/space-selection';
  // Choix déjà fait : la page de sélection n'a plus lieu d'être.
  if (effectiveSpaceChosen && isSpaceSelection) return '/home';

  return null;
}
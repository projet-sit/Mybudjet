import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/forgot_password_screen.dart';
import '../features/auth/login_screen.dart';
import '../features/auth/register_screen.dart';
import '../features/auth/email_verification_screen.dart';
import '../features/onboarding/wallet_setup_screen.dart';
import '../features/savings/savings_screen.dart';
import '../features/wallets/wallets_screen.dart';
import '../features/recurring/recurring_screen.dart';
import '../features/shell/main_shell.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/splash/splash_screen.dart';
import '../features/help/help_screen.dart';
import '../features/profile/privacy_policy_screen.dart';
import '../features/profile/notification_detection_screen.dart';
import '../features/profile/personal_settings_screen.dart';
import '../features/enterprise/enterprise_settings_screen.dart';
import '../features/account/account_settings_screen.dart';
import '../features/enterprise/enterprise_documents_screen.dart';
import '../features/enterprise/enterprise_setup_screen.dart';
import '../features/enterprise/enterprise_shell_screen.dart';
import '../features/enterprise/enterprise_subscription_screen.dart';
import '../features/enterprise/enterprise_collaborators_screen.dart';
import '../features/enterprise/enterprise_invitations_screen.dart';
import '../features/spaces/space_selection_screen.dart';
import '../features/stats/stats_screen.dart';
import '../providers/auth_provider.dart';
import '../providers/onboarding_provider.dart';
import '../providers/space_provider.dart';
import '../services/auth_repository.dart';
import 'app_redirect.dart';

/// Notifie le routeur des changements d'auth/onboarding/espace sans recrÃ©er
/// GoRouter (un seul routeur, une seule pile de navigation â€” jamais de
/// redirection perdue Ã  la fin d'une inscription).
class _RouterTransitionNotifier extends ChangeNotifier {
  _RouterTransitionNotifier(Ref ref) {
    ref.listen(authControllerProvider, (_, _) => notifyListeners());
    ref.listen(onboardingSeenProvider, (_, _) => notifyListeners());
    ref.listen(activeSpaceProvider, (_, _) => notifyListeners());
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final transition = _RouterTransitionNotifier(ref);
  ref.onDispose(transition.dispose);

  return GoRouter(
    initialLocation: '/',
    debugLogDiagnostics: false,
    refreshListenable: transition,
    redirect: (context, state) {
      // Lu Ã  CHAQUE redirection : la valeur peut changer en cours de session
      // (l'utilisateur vient de terminer l'onboarding ou de crÃ©er son compte).
      final auth = ref.read(authControllerProvider);
      final activeSpace = ref.read(activeSpaceProvider);
      return appRedirect(
        onboardingSeen: ref.read(onboardingSeenProvider),
        authLoading: auth.isLoading,
        loggedIn: auth.value != null,
        spaceChosen: activeSpace != null,
        activeSpace: activeSpace,
        location: state.matchedLocation,
      );
    },
    routes: [
      GoRoute(path: '/', redirect: (_, _) => '/home'),
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: '/splash',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(
        path: '/register',
        builder: (context, state) => RegisterScreen(
          initialEmail: state.uri.queryParameters['email'] ?? '',
        ),
      ),
      GoRoute(
        path: '/verify-email',
        builder: (context, state) {
          final challenge = state.extra;
          if (challenge is! RegistrationChallenge) {
            return const RegisterScreen();
          }
          return EmailVerificationScreen(challenge: challenge);
        },
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (context, state) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: '/wallet-setup',
        builder: (context, state) => const WalletSetupScreen(),
      ),
      GoRoute(path: '/home', builder: (context, state) => const MainShell()),
      GoRoute(
        path: '/savings',
        builder: (context, state) => const SavingsScreen(),
      ),
      GoRoute(
        path: '/wallets',
        builder: (context, state) => const WalletsScreen(),
      ),
      GoRoute(
        path: '/recurring',
        builder: (context, state) => const RecurringScreen(),
      ),
      GoRoute(path: '/stats', builder: (context, state) => const StatsScreen()),
      GoRoute(path: '/help', builder: (context, state) => const HelpScreen()),
      GoRoute(
        path: '/privacy-policy',
        builder: (context, state) => const PrivacyPolicyScreen(),
      ),
      GoRoute(
        path: '/notification-detection',
        builder: (context, state) => const NotificationDetectionScreen(),
      ),
      GoRoute(
        path: '/space-selection',
        builder: (context, state) => const SpaceSelectionScreen(),
      ),
      GoRoute(
        path: '/personal/settings',
        builder: (context, state) => const PersonalSettingsScreen(),
      ),
      GoRoute(
        path: '/enterprise/settings',
        builder: (context, state) => const EnterpriseSettingsScreen(),
      ),
      GoRoute(
        path: '/enterprise/collaborators',
        builder: (context, state) => const EnterpriseCollaboratorsScreen(),
      ),
      GoRoute(
        path: '/enterprise/invitations',
        builder: (context, state) => const EnterpriseInvitationsScreen(),
      ),
      GoRoute(
        path: '/account/settings',
        builder: (context, state) => const AccountSettingsScreen(),
      ),
      GoRoute(
        path: '/enterprise',
        builder: (context, state) => const EnterpriseDocumentsScreen(),
      ),
      GoRoute(
        path: '/enterprise/setup',
        builder: (context, state) => const EnterpriseSetupScreen(),
      ),
      GoRoute(
        path: '/enterprise/home',
        builder: (context, state) => const EnterpriseShellScreen(),
      ),
      GoRoute(
        path: '/enterprise/subscription',
        builder: (context, state) => const EnterpriseSubscriptionScreen(),
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      appBar: AppBar(title: const Text('Page introuvable')),
      body: Center(child: Text(state.error?.message ?? 'Page introuvable')),
    ),
  );
});

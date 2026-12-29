import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/email_verification_screen.dart';
import '../features/auth/forgot_password_screen.dart';
import '../features/auth/login_screen.dart';
import '../features/auth/register_screen.dart';
import '../features/goals/goals_screen.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/onboarding/wallet_setup_screen.dart';
import '../features/periods/periods_history_screen.dart';
import '../features/profile/privacy_policy_screen.dart';
import '../features/recurring/recurring_screen.dart';
import '../features/savings/savings_screen.dart';
import '../features/shell/main_shell.dart';
import '../features/splash/splash_screen.dart';
import '../features/stats/stats_screen.dart';
import '../providers/auth_provider.dart';
import '../providers/onboarding_provider.dart';
import '../services/auth_repository.dart';
import 'app_redirect.dart';

final routerProvider = Provider<GoRouter>((ref) {
  // Notifier réutilisé pour rafraîchir les redirections SANS recréer GoRouter
  // à chaque changement d'état d'auth (évite de renvoyer l'utilisateur sur
  // /splash pendant la connexion ou l'inscription).
  final refresh = ValueNotifier<int>(0);
  ref.listen(authControllerProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  final router = GoRouter(
    initialLocation: '/',
    debugLogDiagnostics: false,
    refreshListenable: refresh,
    redirect: (context, state) {
      final onboardingSeen = ref.read(onboardingSeenProvider);
      final authState = ref.read(authControllerProvider);
      return appRedirect(
        onboardingSeen: onboardingSeen,
        authLoading: authState.isLoading,
        loggedIn: authState.value != null,
        location: state.matchedLocation,
      );
    },
    routes: [
      GoRoute(path: '/', redirect: (_, _) => '/home'),
      GoRoute(path: '/onboarding', builder: (context, state) => const OnboardingScreen()),
      GoRoute(path: '/splash', builder: (context, state) => const SplashScreen()),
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
      GoRoute(path: '/forgot-password', builder: (context, state) => const ForgotPasswordScreen()),
      GoRoute(path: '/privacy-policy', builder: (context, state) => const PrivacyPolicyScreen()),
      GoRoute(path: '/wallet-setup', builder: (context, state) => const WalletSetupScreen()),
      GoRoute(path: '/home', builder: (context, state) => const MainShell()),
      GoRoute(path: '/savings', builder: (context, state) => const SavingsScreen()),
      GoRoute(path: '/goals', builder: (context, state) => const GoalsScreen()),
      GoRoute(path: '/recurring', builder: (context, state) => const RecurringScreen()),
      GoRoute(path: '/periods', builder: (context, state) => const PeriodsHistoryScreen()),
      GoRoute(path: '/stats', builder: (context, state) => const StatsScreen()),
    ],
    errorBuilder: (context, state) => Scaffold(
      appBar: AppBar(title: const Text('Page introuvable')),
      body: Center(child: Text(state.error?.message ?? 'Page introuvable')),
    ),
  );

  ref.onDispose(router.dispose);
  return router;
});

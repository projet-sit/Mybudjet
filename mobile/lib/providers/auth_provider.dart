import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/user.dart' show AuthSession;
import '../services/auth_repository.dart';
import '../services/api_client.dart';
import '../services/cache_service.dart';
import '../services/outbox.dart';
import 'category_provider.dart';
import 'epoch_reset_provider.dart';
import 'profile_photo_provider.dart';
import 'space_provider.dart';
import 'transaction_provider.dart';
import 'sync_provider.dart';
import 'wallet_provider.dart';

/// Signal transitoire « auth fraîche » posé par register/login :
/// MainShell affiche alors la boîte de confirmation « Compte créé ! » /
/// « Connexion réussie ! » (une seule fois).
enum AuthNotice { login, register }

class AuthNoticeController extends Notifier<AuthNotice?> {
  @override
  AuthNotice? build() => null;

  void set(AuthNotice? notice) => state = notice;
}

final authNoticeProvider = NotifierProvider<AuthNoticeController, AuthNotice?>(
  AuthNoticeController.new,
);

/// Session courante (null si non connecté).
/// États exposés : chargement / session / échec (messages en français).
class AuthController extends AsyncNotifier<AuthSession?> {
  @override
  FutureOr<AuthSession?> build() async {
    final session = await AuthRepository.instance.restoreSession();
    if (session != null) {
      // Validation en arrière-plan : l'app est déjà sur l'accueil avec les
      // données en cache ; on confirme juste que le token est toujours valide.
      unawaited(_validateInBackground(session));
    }
    return session;
  }

  Future<void> _validateInBackground(AuthSession session) async {
    try {
      final user = await AuthRepository.instance.me();
      // Changement côté serveur : effacement des caches locaux + signal d'epoch.
      if (user.dataEpoch != session.user.dataEpoch) {
        await CacheService.instance.clearAllCaches();
        await Outbox.instance.clearAll();
        await ref.read(profilePhotoProvider.notifier).clear();
        ref.invalidate(walletControllerProvider);
        ref.invalidate(transactionsProvider);
        ref.invalidate(dashboardControllerProvider);
        ref.invalidate(budgetsControllerProvider);
        ref.invalidate(statsControllerProvider);
        ref.invalidate(categoriesProvider);
        unawaited(ref.read(syncInfoProvider.notifier).refresh());
        final refreshed = AuthSession(
          user: user,
          accessToken: session.accessToken,
          refreshToken: session.refreshToken,
        );
        await AuthRepository.instance.persistSession(refreshed);
        state = AsyncData(refreshed);
        ref.read(epochResetProvider.notifier).set(user.dataEpoch);
        return;
      }
      final refreshed = AuthSession(
        user: user,
        accessToken: session.accessToken,
        refreshToken: session.refreshToken,
      );
      await AuthRepository.instance.persistSession(refreshed);
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        // Jeton refusé : on tente un rafraîchissement avant d'abandonner la session.
        final ok = await _refreshSession();
        if (!ok) {
          await AuthRepository.instance.clearSession();
          state = const AsyncData(null);
        }
        return;
      }
      // Backend injoignable : la session locale est conservée (repli local).
    } catch (_) {
      // Idem : jamais de déconnexion forcée sur une panne transitoire.
    }
  }

  /// Tente de renouveler la session via le refresh token.
  /// Retourne true si une nouvelle session est en place.
  Future<bool> _refreshSession() async {
    final current =
        state.value ?? await AuthRepository.instance.restoreSession();
    if (current == null) return false;
    try {
      final session = await AuthRepository.instance.refresh(
        current.refreshToken,
      );
      await AuthRepository.instance.persistSession(session);
      state = AsyncData(session);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Revalidation complète : connectivité re-vérifiée par l'appelant,
  /// jeton rafraîchi si besoin. Appelée au retour au premier plan.
  Future<void> revalidate() async {
    final session = state.value;
    if (session == null) return;
    await _validateInBackground(session);
  }

  /// Installe une session fraîche (ex. après une remise à zéro) sans déclencher
  /// de détection de changement d'epoch. La persistence est déjà faite par
  /// l'appelant (resetAccount).
  void setSession(AuthSession session) {
    state = AsyncData(session);
  }

  Future<void> register({
    required String displayName,
    required String phone,
    required String password,
    String? email,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final session = await AuthRepository.instance.register(
        displayName: displayName,
        phone: phone,
        password: password,
        email: email,
      );
      return session;
    });
    if (state.hasValue) {
      ref.invalidate(walletControllerProvider);
      ref.read(authNoticeProvider.notifier).set(AuthNotice.register);
    }
  }

  Future<RegistrationChallenge> requestRegistrationCode({
    required String displayName,
    required String email,
    required String password,
    required bool acceptedTerms,
  }) => AuthRepository.instance.requestRegistrationCode(
    displayName: displayName,
    email: email,
    password: password,
    acceptedTerms: acceptedTerms,
  );

  Future<RegistrationChallenge> resendRegistrationCode(String challengeId) =>
      AuthRepository.instance.resendRegistrationCode(challengeId);

  Future<void> cancelRegistrationCode(String challengeId) =>
      AuthRepository.instance.cancelRegistrationCode(challengeId);

  Future<RegistrationChallenge> resendVerificationForAccount({
    required String email,
    required String password,
  }) => AuthRepository.instance.resendVerificationForAccount(
    email: email,
    password: password,
  );

  Future<AuthSession> verifyRegistrationCode({
    required String challengeId,
    required String code,
  }) => AuthRepository.instance.verifyRegistrationCode(
    challengeId: challengeId,
    code: code,
  );

  /// Publie la session après fermeture de la boîte OTP, afin que la
  /// redirection du routeur ne détruise pas le dialogue pendant son animation.
  Future<void> completeRegistration(AuthSession session) async {
    await ref.read(activeSpaceProvider.notifier).set(ActiveSpaceNotifier.personal);
    state = AsyncData(session);
    ref.invalidate(walletControllerProvider);
    ref.read(authNoticeProvider.notifier).set(AuthNotice.register);
  }

  Future<void> login({required String phone, required String password}) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      return AuthRepository.instance.login(phone: phone, password: password);
    });
    if (state.hasValue) {
      ref.invalidate(walletControllerProvider);
      ref.read(authNoticeProvider.notifier).set(AuthNotice.login);
    }
  }

  Future<void> logout() async {
    // Déconnexion de tous les appareils (révoque tous les refresh tokens).
    await AuthRepository.instance.logoutAll();
    ref.invalidate(walletControllerProvider);
    // L'espace choisi ne doit jamais être hérité par un autre compte sur le
    // même appareil : on efface le choix local et l'état serveur mis en cache.
    await ref.read(activeSpaceProvider.notifier).clear();
    ref.invalidate(spacesProvider);
    state = const AsyncData(null);
  }

  /// Initialise le rafraîchissement automatique du jeton d'accès sur ApiClient.
  /// Appelé au démarrage de l'app (main.dart) et à chaque création du provider.
  static void configureAuthClient() {
    ApiClient.setAuthProviders(
      tokenRefresher: (refreshToken) async {
        try {
          final session = await AuthRepository.instance.refresh(refreshToken);
          return session.accessToken;
        } catch (_) {
          return null;
        }
      },
      currentRefreshTokenProvider: () async {
        final session = await AuthRepository.instance.restoreSession();
        return session?.refreshToken;
      },
    );
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await AuthRepository.instance.changePassword(
      currentPassword: currentPassword,
      newPassword: newPassword,
    );
    ref.invalidate(walletControllerProvider);
    state = const AsyncData(null);
  }
  Future<void> deleteAccount() async {
    await AuthRepository.instance.deleteAccount();
    ref.invalidate(walletControllerProvider);
    await ref.read(activeSpaceProvider.notifier).clear();
    ref.invalidate(spacesProvider);
    state = const AsyncData(null);
  }

  /// Message d'erreur lisible à partir d'une AsyncError.
  ///
  /// Retourne une chaîne VIDE pour les échecs de connectivité (timeout,
  /// serveur endormi, pas de réseau…) : tant que le réseau ne marche pas,
  /// RIEN ne doit s'afficher. Les vraies erreurs (validation, e-mail déjà
  /// utilisé, mot de passe incorrect…) gardent leur message actionnable.
  static String messageFrom(Object error) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map<String, dynamic> &&
          data['error'] is Map<String, dynamic>) {
        final err = data['error'] as Map<String, dynamic>;
        if (err['message'] is String) return err['message'] as String;
      }
      switch (error.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.receiveTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.connectionError:
        case DioExceptionType.badCertificate:
        case DioExceptionType.cancel:
          // Connectivité : silence tant que le réseau ne fonctionne pas.
          return '';
        case DioExceptionType.badResponse:
          return 'Le serveur rencontre un problème — réessaie dans un instant';
        default:
          // Connectivité (ou inconnue) : silence aussi.
          return '';
      }
    }
    if (error is FormatException || error is TypeError) {
      // Réponse inexploitable (version incompatible) : pas de message technique.
      return 'Réponse inattendue — réessaie dans un instant';
    }
    return '';
  }
}

/// Provider global de session d'authentification.
final authControllerProvider =
    AsyncNotifierProvider<AuthController, AuthSession?>(AuthController.new);

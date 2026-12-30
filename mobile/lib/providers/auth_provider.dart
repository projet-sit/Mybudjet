import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/user.dart' show AuthSession;
import '../services/api_client.dart';
import '../services/auth_repository.dart';
import 'wallet_provider.dart';

/// Session courante (null si non connecté).
/// États exposés : chargement / session / échec (messages en français).
class AuthController extends AsyncNotifier<AuthSession?> {
  AuthController({this.initialSession}) : _hasInitialSession = true;

  AuthController.auto()
      : _hasInitialSession = false,
        initialSession = null;

  final bool _hasInitialSession;
  final AuthSession? initialSession;

  @override
  FutureOr<AuthSession?> build() {
    if (_hasInitialSession) {
      final session = initialSession;
      if (session != null) {
        ApiClient.instance.setAccessToken(session.accessToken);
        unawaited(_validateInBackground(session));
      }
      // Retour SYNCHRONE : jamais d'écran /splash au démarrage.
      return session;
    }
    return _restoreAsync();
  }

  Future<AuthSession?> _restoreAsync() async {
    AuthSession? session;
    try {
      session = await AuthRepository.instance
          .restoreSession()
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      session = null;
    }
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
    final current = state.value ?? await AuthRepository.instance.restoreSession();
    if (current == null) return false;
    try {
      final session = await AuthRepository.instance.refresh(current.refreshToken);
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

  Future<void> register({
    required String displayName,
    required String email,
    required String password,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final session = await AuthRepository.instance.register(
        displayName: displayName,
        email: email,
        password: password,
      );
      return session;
    });
    if (state.hasValue) {
      ref.invalidate(walletControllerProvider);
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

  /// Publie la session après validation du code e-mail : le compte est alors
  /// actif et l'utilisateur entre directement sur l'accueil.
  Future<void> completeRegistration(AuthSession session) async {
    state = AsyncData(session);
    ref.invalidate(walletControllerProvider);
  }

  Future<void> login({required String phone, required String password}) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      return AuthRepository.instance.login(phone: phone, password: password);
    });
    if (state.hasValue) {
      ref.invalidate(walletControllerProvider);
    }
  }

  Future<void> updateDisplayName(String displayName) async {
    final current = state.value;
    if (current == null) return;
    final updatedUser = await AuthRepository.instance.updateDisplayName(displayName);
    final updatedSession = AuthSession(
      user: updatedUser,
      accessToken: current.accessToken,
      refreshToken: current.refreshToken,
    );
    await AuthRepository.instance.persistSession(updatedSession);
    state = AsyncData(updatedSession);
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) =>
      AuthRepository.instance.changePassword(
        currentPassword: currentPassword,
        newPassword: newPassword,
      );

  Future<void> logout() async {
    await AuthRepository.instance.logout();
    ref.invalidate(walletControllerProvider);
    state = const AsyncData(null);
  }

  Future<void> clearLocalSession() async {
    await AuthRepository.instance.clearSession();
    ref.invalidate(walletControllerProvider);
    state = const AsyncData(null);
  }

  Future<void> deleteAccount() async {
    await AuthRepository.instance.deleteAccount();
    ref.invalidate(walletControllerProvider);
    state = const AsyncData(null);
  }

  /// Message d'erreur lisible à partir d'une AsyncError.
  static String messageFrom(Object error) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map<String, dynamic> && data['error'] is Map<String, dynamic>) {
        final err = data['error'] as Map<String, dynamic>;
        if (err['message'] is String) return err['message'] as String;
      }
      switch (error.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.receiveTimeout:
          return 'Délai dépassé — vérifie ta connexion';
        case DioExceptionType.sendTimeout:
          return 'Envoi trop long — vérifie ta connexion et réessaie';
        case DioExceptionType.connectionError:
          return 'Impossible de joindre le serveur — vérifie que l’API est démarrée et réessaie';
        case DioExceptionType.badCertificate:
          return 'Certificat du serveur invalide — contacte le support';
        case DioExceptionType.badResponse:
          return 'Le serveur n’a pas pu traiter la demande — réessaie';
        case DioExceptionType.cancel:
          return 'Demande annulée — réessaie';
        default:
          return 'Connexion au serveur impossible — vérifie ta connexion et réessaie';
      }
    }
    if (error is FormatException) {
      return 'Réponse du serveur invalide — vérifie que le backend est à jour';
    }
    if (error is TypeError) {
      return 'Réponse du serveur inattendue — vérifie que le backend est à jour';
    }
    return 'Connexion impossible — réessaie dans un instant';
  }
}

/// Provider global de session d'authentification.
final authControllerProvider =
    AsyncNotifierProvider<AuthController, AuthSession?>(AuthController.auto);

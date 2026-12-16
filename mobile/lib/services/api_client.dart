import 'dart:async';
import 'dart:developer' as developer;

import 'package:dio/dio.dart';

import '../config/app_env.dart';
import 'api_read_cache.dart';

/// Callback pour renouveler le jeton d'accès à partir du refresh token.
/// Retourne le nouveau access token (ou null si échec / révocation).
typedef TokenRefresher = Future<String?> Function(String refreshToken);

/// Callback pour obtenir le refresh token courant depuis le stockage local.
typedef CurrentRefreshTokenProvider = Future<String?> Function();

/// Client HTTP centralisé (Dio) pour toutes les communications avec le backend.
///
/// Le backend (Render, plan gratuit) dort après inactivité : le premier appel
/// peut prendre ~30-60 s à répondre. La stratégie est donc :
/// 1. un appel de réveil discret au démarrage et au retour au premier plan ;
/// 2. des lectures (GET) avec nouvel essai et délai croissant ;
/// 3. des messages d'erreur simples, jamais « hors ligne » (réservé au réseau réel).
class ApiClient {
  ApiClient._internal() {
    _dio = Dio(
      BaseOptions(
        baseUrl: AppEnv.apiBaseUrl,
        connectTimeout: const Duration(seconds: 12),
        receiveTimeout: const Duration(seconds: 25),
        sendTimeout: const Duration(seconds: 12),
        headers: {'Content-Type': 'application/json', 'Accept-Language': _language},
      ),
    );
    _dio.interceptors.add(_timingInterceptor());
    _dio.interceptors.add(_readCacheInterceptor());
    _dio.interceptors.add(_retryInterceptor());
    _dio.interceptors.add(_authInterceptor());
  }

  static ApiClient? _instance;

  static ApiClient get instance => _instance ??= ApiClient._internal();

  /// Langue courante des messages serveur, appliquée dès la construction.
  static String _language = 'fr';

  /// Callback pour renouveler le jeton d'accès à partir du refresh token.
  /// Retourne le nouveau access token (ou null si échec/revocation).
  static TokenRefresher? _tokenRefresher;

  /// Callback pour obtenir le refresh token courant (depuis le stockage local).
  static CurrentRefreshTokenProvider? _currentRefreshTokenProvider;

  /// Configure les callbacks d'authentification (à appeler au démarrage de l'app).
  static void setAuthProviders({
    required TokenRefresher tokenRefresher,
    required CurrentRefreshTokenProvider currentRefreshTokenProvider,
  }) {
    _tokenRefresher = tokenRefresher;
    _currentRefreshTokenProvider = currentRefreshTokenProvider;
  }

  late final Dio _dio;
  String? _accessToken;
  final ApiReadCache _readCache = ApiReadCache();

  /// Requêtes en attente pendant qu'un refresh de token est en cours.
  final List<_PendingRequest> _pendingQueue = [];
  bool _isRefreshing = false;

  /// Échec du refresh : invalide le token local et rejette toutes les requêtes en attente.
  Future<void> _onRefreshFailed() async {
    setAccessToken(null);
    for (final pending in _pendingQueue) {
      pending.completer.completeError(
        DioException(
          requestOptions: pending.options,
          message: 'Session expirée',
          type: DioExceptionType.badResponse,
          response: Response(
            requestOptions: pending.options,
            statusCode: 401,
          ),
        ),
      );
    }
    _pendingQueue.clear();
  }

  /// Appel de réveil discret : réveille le backend endormi sans bloquer l'UI.
  /// L'erreur éventuelle est ignorée — c'est juste un battement de cœur.
  Future<void> wake() async {
    try {
      await _dio.get<Map<String, dynamic>>(
        '/health',
        options: Options(
          receiveTimeout: const Duration(seconds: 45),
          connectTimeout: const Duration(seconds: 45),
        ),
      );
    } catch (_) {
      // Réveil en arrière-plan : on ne remonte rien à l'utilisateur.
    }
  }

  void setAccessToken(String? token) {
    if (_accessToken != token) _readCache.clear();
    _accessToken = token;
  }

  /// Langue des messages d'erreur renvoyés par le serveur (`Accept-Language`).
  ///
  /// Statique : mémorisée même si le client n'est pas encore construit, pour
  /// que la préférence de langue ne déclenche pas la création du client.
  static void setLanguage(String languageCode) {
    _language = languageCode == 'en' ? 'en' : 'fr';
    _instance?._dio.options.headers['Accept-Language'] = _language;
  }

  InterceptorsWrapper _readCacheInterceptor() {
    String? cacheKey(RequestOptions options) {
      if (options.method.toUpperCase() != 'GET' ||
          options.extra['forceNetwork'] == true ||
          options.responseType != ResponseType.json) {
        return null;
      }
      final path = options.uri.path;
      if (path.contains('/auth/') ||
          path.endsWith('/auth') ||
          path.contains('/me/')) {
        return null;
      }
      if (!RegExp(
        r'/api/v1/(wallets|categories|spaces|enterprise)(?:/|$)',
      ).hasMatch(path)) {
        return null;
      }
      return '${options.uri.path}?${options.uri.query}';
    }

    return InterceptorsWrapper(
      onRequest: (options, handler) {
        if (options.method.toUpperCase() != 'GET') _readCache.clear();
        final key = cacheKey(options);
        if (key != null) {
          final cached = _readCache.read(key);
          if (cached != null) {
            return handler.resolve(
              Response<dynamic>(
                requestOptions: options,
                data: cached,
                statusCode: 200,
              ),
            );
          }
        }
        handler.next(options);
      },
      onResponse: (response, handler) {
        final key = cacheKey(response.requestOptions);
        if (key != null &&
            response.statusCode != null &&
            response.statusCode! >= 200 &&
            response.statusCode! < 300) {
          _readCache.write(key, response.data);
        }
        handler.next(response);
      },
      onError: (error, handler) {
        if (error.requestOptions.method.toUpperCase() != 'GET') {
          _readCache.clear();
        }
        handler.next(error);
      },
    );
  }

  String? get accessToken => _accessToken;

  /// Chronomètre chaque tentative réseau sans journaliser les données envoyées.
  InterceptorsWrapper _timingInterceptor() {
    return InterceptorsWrapper(
      onRequest: (options, handler) {
        options.extra['_mybudget_request_timer'] = Stopwatch()..start();
        handler.next(options);
      },
      onResponse: (response, handler) {
        _logNetworkTiming(response.requestOptions, response.statusCode, null);
        handler.next(response);
      },
      onError: (error, handler) {
        _logNetworkTiming(
          error.requestOptions,
          error.response?.statusCode,
          error.type.name,
        );
        handler.next(error);
      },
    );
  }

  void _logNetworkTiming(
    RequestOptions options,
    int? statusCode,
    String? errorType,
  ) {
    final timer = options.extra['_mybudget_request_timer'];
    if (timer is! Stopwatch) return;
    final route = options.uri.path.replaceAll(
      RegExp(r'/[0-9a-fA-F-]{20,}'),
      '/:id',
    );
    developer.log(
      'method=${options.method} route=$route status=${statusCode ?? '-'} '
      'durationMs=${timer.elapsedMilliseconds}${errorType == null ? '' : ' error=$errorType'}',
      name: 'mybudget.network',
    );
  }

  /// Nouvel essai automatique pour les LECTURES uniquement (idempotentes) :
  /// 2 tentatives supplémentaires avec délai croissant (1 s puis 3 s).
  InterceptorsWrapper _retryInterceptor() {
    return InterceptorsWrapper(
      onError: (error, handler) async {
        final options = error.requestOptions;
        final isGet = options.method.toUpperCase() == 'GET';
        final attempt = (options.extra['retry_attempt'] as int?) ?? 0;
        final retriable =
            isGet &&
            attempt < 2 &&
            (error.type == DioExceptionType.connectionTimeout ||
                error.type == DioExceptionType.receiveTimeout ||
                error.type == DioExceptionType.sendTimeout ||
                error.type == DioExceptionType.connectionError);
        if (!retriable) {
          return handler.next(error);
        }
        options.extra['retry_attempt'] = attempt + 1;
        final delay = attempt == 0
            ? const Duration(seconds: 1)
            : const Duration(seconds: 3);
        await Future<void>.delayed(delay);
        try {
          final response = await _dio.fetch<dynamic>(options);
          return handler.resolve(response);
        } on DioException catch (e) {
          return handler.next(e);
        }
      },
    );
  }

  InterceptorsWrapper _authInterceptor() {
    return InterceptorsWrapper(
      onRequest: (options, handler) {
        if (_accessToken != null) {
          options.headers['Authorization'] = 'Bearer $_accessToken';
        }
        handler.next(options);
      },
      onError: (error, handler) async {
        // Seules les 401 liées à l'expiration du jeton d'accès déclenchent un refresh.
        if (error.response?.statusCode != 401) {
          return handler.next(error);
        }

        final options = error.requestOptions;

        // Éviter les boucles infinies : ne pas retry si on vient déjà de refresh.
        if (options.extra['_auth_retried'] == true) {
          await _onRefreshFailed();
          return handler.next(error);
        }

        // Si un refresh est déjà en cours, mettre cette requête en attente.
        if (_isRefreshing) {
          final completer = Completer<Response<dynamic>>();
          _pendingQueue.add(_PendingRequest(options, completer));
          try {
            final response = await completer.future.timeout(
              const Duration(seconds: 30),
              onTimeout: () => throw DioException(
                requestOptions: options,
                message: 'Refresh timeout',
                type: DioExceptionType.receiveTimeout,
              ),
            );
            return handler.resolve(response);
          } catch (e) {
            return handler.next(e as DioException);
          }
        }

        _isRefreshing = true;
        try {
          final currentRefreshToken = await _currentRefreshTokenProvider?.call();
          if (currentRefreshToken == null || _tokenRefresher == null) {
            await _onRefreshFailed();
            return handler.next(error);
          }

          final newAccessToken = await _tokenRefresher!(currentRefreshToken);
          if (newAccessToken == null) {
            await _onRefreshFailed();
            return handler.next(error);
          }

          // Mettre à jour le token dans ApiClient.
          setAccessToken(newAccessToken);

          // Rejouer la requête échouée.
          options.headers['Authorization'] = 'Bearer $newAccessToken';
          options.extra['_auth_retried'] = true;
          final retryResponse = await _dio.fetch(options);

          // Rejouer toutes les requêtes en attente.
          final pending = List<_PendingRequest>.from(_pendingQueue);
          _pendingQueue.clear();
          for (final pendingReq in pending) {
            try {
              pendingReq.options.headers['Authorization'] = 'Bearer $newAccessToken';
              pendingReq.options.extra['_auth_retried'] = true;
              final response = await _dio.fetch(pendingReq.options);
              pendingReq.completer.complete(response);
            } catch (e) {
              pendingReq.completer.completeError(e as DioException);
            }
          }

          return handler.resolve(retryResponse);
        } catch (_) {
          await _onRefreshFailed();
          return handler.next(error);
        } finally {
          _isRefreshing = false;
        }
      },
    );
  }

  Dio get dio => _dio;
}

/// Requête mise en attente pendant le refresh d'un jeton.
class _PendingRequest {
  final RequestOptions options;
  final Completer<Response<dynamic>> completer;
  _PendingRequest(this.options, this.completer);
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/theme/app_theme.dart';
import 'providers/app_prefs_provider.dart';
import 'providers/auth_provider.dart';
import 'providers/onboarding_provider.dart';
import 'providers/sync_provider.dart';
import 'providers/transaction_provider.dart';
import 'providers/wallet_provider.dart';
import 'routing/app_router.dart';
import 'services/api_client.dart';
import 'services/error_reporter.dart';
import 'services/outbox.dart';
import 'services/token_storage.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  ErrorReporter.installGlobalHooks();
  await runZonedGuarded(() async {
    await _bootstrap();
  }, (error, stack) => ErrorReporter.reportError(error: error, stack: stack, screen: 'zone'));
}

Future<void> _bootstrap() async {
  // Chargement en parallèle pour démarrer runApp le plus vite possible.
  final results = await Future.wait([
    dotenv.load(fileName: '.env'),
    initializeDateFormatting('fr_FR'),
    SharedPreferences.getInstance(),
  ]);
  final prefs = results[2] as SharedPreferences;
  final onboardingSeen = OnboardingSeenNotifier.hasSeenCurrentVersion(prefs);
  // Session lue de façon SYNCHRONE avant runApp : l'app s'ouvre directement
  // sur l'accueil ou la connexion, sans jamais rester bloquée sur /splash.
  final initialSession = TokenStorage().loadSessionFromPrefs(prefs);
  if (initialSession != null) {
    ApiClient.instance.setAccessToken(initialSession.accessToken);
  }
  // Réveil discret du backend (plan gratuit : il dort après inactivité).
  unawaited(ApiClient.instance.wake());
  runApp(
    ProviderScope(
      overrides: [
        // L'onboarding est lu ici : jamais d'affichage au-delà de la 1re ouverture.
        onboardingSeenProvider.overrideWith(() => OnboardingSeenNotifier(onboardingSeen)),
        authControllerProvider.overrideWith(
          () => AuthController(initialSession: initialSession),
        ),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends ConsumerStatefulWidget {
  const MyApp({super.key});

  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp> {
  AppLifecycleListener? _lifecycle;
  bool _resumeRunning = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _onResume);
  }

  /// Retour au premier plan : tout est revérifié proprement —
  /// jamais besoin de se déconnecter/reconnecter.
  Future<void> _onResume() async {
    if (_resumeRunning) return;
    _resumeRunning = true;
    try {
      // 1. Connectivité recalculée (quitte seul l'état à jour).
      await ref.read(syncInfoProvider.notifier).refresh();
      // 2. Réveil discret du backend + revalidation de la session (jeton).
      ApiClient.instance.wake();
      await ref.read(authControllerProvider.notifier).revalidate();
      // 3. Rejoue les écritures en attente, puis rafraîchit tout.
      final flushResult = await Outbox.instance.flush();
      if (flushResult.hasFailures) {
        ref.read(syncNoticeProvider.notifier).setFailed(
              flushResult.failures.length,
              flushResult.failures.first.message,
            );
      } else if (flushResult.replayed > 0) {
        ref.read(syncNoticeProvider.notifier).clear();
      }
      await ref.read(walletControllerProvider.notifier).refresh();
      ref.invalidate(dashboardControllerProvider);
      ref.invalidate(transactionsProvider);
      await ref.read(syncInfoProvider.notifier).refresh();
    } finally {
      _resumeRunning = false;
    }
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    final themeMode = ref.watch(themeControllerProvider).value ?? ThemeMode.light;

    return MaterialApp.router(
      title: 'MyBudget',      debugShowCheckedModeBanner: false,
      locale: const Locale('fr', 'FR'),
      supportedLocales: const [Locale('fr', 'FR')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}

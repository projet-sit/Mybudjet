import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mybudget/models/user.dart';
import 'package:mybudget/models/wallet.dart';
import 'package:mybudget/models/dashboard.dart';
import 'package:mybudget/features/onboarding/onboarding_screen.dart';
import 'package:mybudget/providers/auth_provider.dart';
import 'package:mybudget/providers/onboarding_provider.dart';
import 'package:mybudget/providers/period_summary_provider.dart';
import 'package:mybudget/providers/space_provider.dart';
import 'package:mybudget/providers/transaction_provider.dart';
import 'package:mybudget/providers/wallet_provider.dart';
import 'package:mybudget/routing/app_redirect.dart';
import 'package:mybudget/routing/app_router.dart';
import 'package:mybudget/services/auth_repository.dart';

import 'helpers/localized_app.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dotenv.loadFromString(
      envString: 'API_BASE_URL=http://localhost:3000/api/v1',
    );
  });

  group('appRedirect', () {
    test('première ouverture : tout mène à l’onboarding', () {
      expect(
        appRedirect(
          onboardingSeen: false,
          authLoading: false,
          loggedIn: false,
          location: '/home',
        ),
        '/onboarding',
      );
      expect(
        appRedirect(
          onboardingSeen: false,
          authLoading: true,
          loggedIn: false,
          location: '/login',
        ),
        '/onboarding',
      );
    });

    test('première ouverture : on reste sur l’onboarding', () {
      expect(
        appRedirect(
          onboardingSeen: false,
          authLoading: false,
          loggedIn: false,
          location: '/onboarding',
        ),
        isNull,
      );
    });

    test(
      'deuxième lancement : jamais l’onboarding (déconnexion → connexion)',
      () {
        expect(
          appRedirect(
            onboardingSeen: true,
            authLoading: false,
            loggedIn: false,
            location: '/onboarding',
          ),
          '/login',
        );
        expect(
          appRedirect(
            onboardingSeen: true,
            authLoading: false,
            loggedIn: true,
            spaceChosen: true,
            location: '/onboarding',
          ),
          '/home',
        );
        expect(
          appRedirect(
            onboardingSeen: true,
            authLoading: false,
            loggedIn: false,
            location: '/home',
          ),
          '/login',
        );
      },
    );

    test('session déjà connectée : directement l’accueil', () {
      expect(
        appRedirect(
          onboardingSeen: true,
          authLoading: false,
          loggedIn: true,
          spaceChosen: true,
          location: '/',
        ),
        isNull,
      );
      expect(
        appRedirect(
          onboardingSeen: true,
          authLoading: false,
          loggedIn: true,
          spaceChosen: true,
          location: '/home',
        ),
        isNull,
      );
    });

    test('écran d’authentification : bloqué une fois connecté', () {
      expect(
        appRedirect(
          onboardingSeen: true,
          authLoading: false,
          loggedIn: true,
          spaceChosen: true,
          location: '/login',
        ),
        '/home',
      );
      expect(
        appRedirect(
          onboardingSeen: true,
          authLoading: false,
          loggedIn: true,
          spaceChosen: true,
          location: '/register',
        ),
        '/home',
      );
    });

    test(
      'un utilisateur connecté peut ouvrir la politique de confidentialité',
      () {
        expect(
          appRedirect(
            onboardingSeen: true,
            authLoading: false,
            loggedIn: true,
            location: '/privacy-policy',
          ),
          isNull,
        );
        expect(
          appRedirect(
            onboardingSeen: true,
            authLoading: false,
            loggedIn: false,
            location: '/privacy-policy',
          ),
          '/login',
        );
      },
    );

    test('restauration de session : /splash, puis décision', () {
      expect(
        appRedirect(
          onboardingSeen: true,
          authLoading: true,
          loggedIn: false,
          location: '/',
        ),
        '/splash',
      );
      expect(
        appRedirect(
          onboardingSeen: true,
          authLoading: true,
          loggedIn: false,
          location: '/splash',
        ),
        isNull,
      );
      expect(
        appRedirect(
          onboardingSeen: true,
          authLoading: false,
          loggedIn: true,
          spaceChosen: true,
          location: '/splash',
        ),
        '/home',
      );
      expect(
        appRedirect(
          onboardingSeen: true,
          authLoading: false,
          loggedIn: false,
          location: '/splash',
        ),
        '/login',
      );
    });

    test('restauration en cours : les écrans d’auth restent accessibles', () {
      expect(
        appRedirect(
          onboardingSeen: true,
          authLoading: true,
          loggedIn: false,
          location: '/register',
        ),
        isNull,
      );
    });
  });

  group('onboardingSeenProvider', () {
    test('markSeen persiste l’indicateur', () async {
      final container = ProviderContainer(
        overrides: [
          onboardingSeenProvider.overrideWith(
            () => OnboardingSeenNotifier(false),
          ),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(onboardingSeenProvider), isFalse);
      await container.read(onboardingSeenProvider.notifier).markSeen();
      expect(container.read(onboardingSeenProvider), isTrue);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(OnboardingSeenNotifier.key), isTrue);
      expect(
        prefs.getInt(OnboardingSeenNotifier.versionKey),
        OnboardingSeenNotifier.currentVersion,
      );
    });

    test('legacy installs see the new onboarding once after upgrade', () async {
      SharedPreferences.setMockInitialValues({
        OnboardingSeenNotifier.key: true,
      });
      var prefs = await SharedPreferences.getInstance();
      expect(OnboardingSeenNotifier.hasSeenCurrentVersion(prefs), isFalse);

      await prefs.setInt(
        OnboardingSeenNotifier.versionKey,
        OnboardingSeenNotifier.currentVersion,
      );
      prefs = await SharedPreferences.getInstance();
      expect(OnboardingSeenNotifier.hasSeenCurrentVersion(prefs), isTrue);
    });
  });

  /// Monte l'onboarding dans un routeur minimal (routes d'atterrissage factices).
  Future<ProviderContainer> pumpOnboarding(
    WidgetTester tester, {
    bool seen = false,
    ThemeMode themeMode = ThemeMode.light,
  }) async {
    final container = ProviderContainer(
      overrides: [
        onboardingSeenProvider.overrideWith(() => OnboardingSeenNotifier(seen)),
      ],
    );
    addTearDown(container.dispose);

    final router = GoRouter(
      initialLocation: '/onboarding',
      routes: [
        GoRoute(
          path: '/onboarding',
          builder: (_, _) => const OnboardingScreen(),
        ),
        GoRoute(
          path: '/register',
          builder: (_, _) =>
              const Scaffold(body: Center(child: Text('register-screen'))),
        ),
        GoRoute(
          path: '/login',
          builder: (_, _) =>
              const Scaffold(body: Center(child: Text('login-screen'))),
        ),
      ],
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: localizedRouterApp(
          routerConfig: router,
          theme: ThemeData.light(),
          darkTheme: ThemeData.dark(),
          themeMode: themeMode,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  group('OnboardingScreen', () {
    testWidgets('chaque diapositive affiche la photo prévue', (tester) async {
      const expectedAssets = [
        'assets/images/onboarding/onboarding_offline_user.jpg',
        'assets/images/onboarding/onboarding_budget_user.jpg',
        'assets/images/onboarding/onboarding_expenses_user.jpg',
      ];
      await pumpOnboarding(tester);
      for (var page = 0; page < expectedAssets.length; page++) {
        expect(
          find.byWidgetPredicate(
            (widget) =>
                widget is Image &&
                widget.image is AssetImage &&
                (widget.image as AssetImage).assetName == expectedAssets[page],
          ),
          findsOneWidget,
          reason: 'La diapositive $page doit charger ${expectedAssets[page]}',
        );
        if (page < expectedAssets.length - 1) {
          await tester.tap(find.text('Suivant'));
          await tester.pumpAndSettle();
        }
      }
    });
    testWidgets(
      'les trois illustrations restent rendues en thème clair et sombre',
      (tester) async {
        for (final mode in [ThemeMode.light, ThemeMode.dark]) {
          await tester.pumpWidget(const SizedBox.shrink());
          await pumpOnboarding(tester, themeMode: mode);

          expect(
            find.bySemanticsLabel('Illustration disponible même sans internet'),
            findsOneWidget,
          );
          for (var page = 1; page < 3; page++) {
            await tester.tap(find.text('Suivant'));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          }
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets('Passer → Inscription, marque l’onboarding vu', (tester) async {
      final container = await pumpOnboarding(tester);

      expect(find.text('MyBudget'), findsOneWidget);
      expect(find.text('Passer'), findsOneWidget);
      expect(find.text('Suivant'), findsOneWidget);
      expect(find.text('Commencer'), findsNothing);

      await tester.tap(find.text('Passer'));
      await tester.pumpAndSettle();

      expect(find.text('register-screen'), findsOneWidget);
      expect(container.read(onboardingSeenProvider), isTrue);
    });

    testWidgets(
      'Suivant → page 2, Suivant → page 3 ; « Passer » absent sur la page 3',
      (tester) async {
        await pumpOnboarding(tester);

        await tester.tap(find.text('Suivant'));
        await tester.pumpAndSettle();
        expect(find.text('Gardez le contrôle de votre budget'), findsOneWidget);
        expect(find.text('Passer'), findsOneWidget);

        await tester.tap(find.text('Suivant'));
        await tester.pumpAndSettle();
        expect(
          find.text('Notez vos dépenses en quelques secondes'),
          findsOneWidget,
        );
        expect(find.text('Commencer'), findsOneWidget);
        expect(find.text("J'ai déjà un compte"), findsOneWidget);
        expect(find.text('Passer'), findsNothing);
      },
    );

    testWidgets('Commencer → Inscription, marque l’onboarding vu', (
      tester,
    ) async {
      final container = await pumpOnboarding(tester);

      await tester.tap(find.text('Suivant'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Suivant'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Commencer'));
      await tester.pumpAndSettle();

      expect(find.text('register-screen'), findsOneWidget);
      expect(container.read(onboardingSeenProvider), isTrue);
    });

    testWidgets("J'ai déjà un compte → Connexion, marque l'onboarding vu", (
      tester,
    ) async {
      final container = await pumpOnboarding(tester);

      await tester.tap(find.text('Suivant'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Suivant'));
      await tester.pumpAndSettle();
      await tester.tap(find.text("J'ai déjà un compte"));
      await tester.pumpAndSettle();

      expect(find.text('login-screen'), findsOneWidget);
      expect(container.read(onboardingSeenProvider), isTrue);
    });

    testWidgets(
      'aucun overflow — 360×640 (portrait), 320×568, paysage 667×375, tablette 800×1100',
      (tester) async {
        final originalSize = tester.view.physicalSize;
        final originalDpr = tester.view.devicePixelRatio;
        addTearDown(() {
          tester.view.physicalSize = originalSize;
          tester.view.devicePixelRatio = originalDpr;
        });
        tester.view.devicePixelRatio = 1.0;

        Future<void> checkAllPages() async {
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('Suivant'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('Suivant'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          // Les deux taps ont bien fait passer en page 3.
          expect(find.text('Commencer'), findsOneWidget);
        }

        for (final size in [
          const Size(320, 568),
          const Size(360, 640),
          const Size(667, 375),
          const Size(800, 1100),
        ]) {
          await tester.pumpWidget(const SizedBox());
          tester.view.physicalSize = size;
          await pumpOnboarding(tester);
          try {
            await checkAllPages();
          } catch (e) {
            debugPrint('FAILED_SIZE=$size');
            rethrow;
          }
        }
      },
    );
  });

  group('routerProvider (intégration, sans réseau)', () {
    AuthSession fakeSession() => AuthSession(
      user: const User(
        id: 'u1',
        displayName: 'Ulrich',
        phone: '+22997000000',
        currency: 'XOF',
        createdAt: null,
      ),
      accessToken: 'access-test',
      refreshToken: 'refresh-test',
    );

    Wallet fakeWallet() => const Wallet(
      id: 'w1',
      userId: 'u1',
      name: 'Portefeuille Test',
      initialAmount: 100000,
      startDate: '2026-11-01',
      currency: 'XOF',
      balance: 85000,
      savingsAmount: 0,
    );

    Future<void> pumpApp(
      WidgetTester tester,
      ProviderContainer container,
    ) async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          // Même approche que l'app : le routeur suit ref.watch(routerProvider).
          child: const _IntegrationApp(),
        ),
      );
      // pumpAndSettle boucle si un widget anime en continu — on avance à la main.
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 150));
      }
    }

    testWidgets('première installation → onboarding au démarrage', (
      tester,
    ) async {
      final container = ProviderContainer(
        overrides: [
          onboardingSeenProvider.overrideWith(
            () => OnboardingSeenNotifier(false),
          ),
          authControllerProvider.overrideWith(
            () => _FakeAuthController(fakeSession()),
          ),
        ],
      );
      addTearDown(container.dispose);

      await pumpApp(tester, container);

      expect(find.text('Disponible même sans internet'), findsOneWidget);
    });

    testWidgets('session connectée et onboarding vu → directement l’accueil', (
      tester,
    ) async {
      final container = ProviderContainer(
        overrides: [
          onboardingSeenProvider.overrideWith(
            () => OnboardingSeenNotifier(true),
          ),
          activeSpaceProvider.overrideWith(
            () => ActiveSpaceNotifier(ActiveSpaceNotifier.personal),
          ),
          authControllerProvider.overrideWith(
            () => _FakeAuthController(fakeSession()),
          ),
          walletControllerProvider.overrideWith(
            () => _FakeWalletController(fakeWallet()),
          ),
          dashboardControllerProvider.overrideWith(
            () => _FakeDashboardController(),
          ),
          transactionsProvider.overrideWith(
            () => _FakeTransactionsController(),
          ),
          budgetsControllerProvider.overrideWith(
            () => _FakeBudgetsController(),
          ),
          periodSummaryProvider.overrideWith((ref) async => null),
        ],
      );
      addTearDown(container.dispose);

      await pumpApp(tester, container);

      // L'accueil est visible (aucune redirection vers l'onboarding/connexion).
      expect(find.text('Reste'), findsOneWidget);
      expect(find.text('Portefeuille Test'), findsOneWidget);
    });

    testWidgets(
      'première installation — Passer → Inscription (pas de retour vers l’onboarding)',
      (tester) async {
        final container = ProviderContainer(
          overrides: [
            onboardingSeenProvider.overrideWith(
              () => OnboardingSeenNotifier(false),
            ),
            authControllerProvider.overrideWith(
              () => _FakeAuthController(null),
            ),
          ],
        );
        addTearDown(container.dispose);

        await pumpApp(tester, container);

        // On est sur l'onboarding (première ouverture).
        expect(find.text('Disponible même sans internet'), findsOneWidget);

        // « Passer » → Inscription, marque vu, et ne renvoie pas à l'onboarding.
        await tester.tap(find.text('Passer'));
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 150));
        }

        expect(find.text('Créer mon compte'), findsOneWidget);
        expect(find.text('Passer'), findsNothing);
        expect(container.read(onboardingSeenProvider), isTrue);
      },
    );

    testWidgets(
      'création de compte → directement sur l’accueil (sans devoir se reconnecter)',
      (tester) async {
        final container = ProviderContainer(
          overrides: [
            onboardingSeenProvider.overrideWith(
              () => OnboardingSeenNotifier(true),
            ),
            activeSpaceProvider.overrideWith(
              () => ActiveSpaceNotifier(ActiveSpaceNotifier.personal),
            ),
            authControllerProvider.overrideWith(
              () => _FakeAuthController(null),
            ),
            walletControllerProvider.overrideWith(
              () => _FakeWalletController(fakeWallet()),
            ),
            dashboardControllerProvider.overrideWith(
              () => _FakeDashboardController(),
            ),
            transactionsProvider.overrideWith(
              () => _FakeTransactionsController(),
            ),
            budgetsControllerProvider.overrideWith(
              () => _FakeBudgetsController(),
            ),
            periodSummaryProvider.overrideWith((ref) async => null),
          ],
        );
        addTearDown(container.dispose);

        await pumpApp(tester, container);

        // Depuis la connexion, ouvrir le nouveau formulaire d'inscription.
        expect(find.text('Se connecter'), findsWidgets);
        await tester.ensureVisible(find.text('Créer un compte'));
        await tester.tap(find.text('Créer un compte'));
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 150));
        }
        expect(find.text('Créer mon compte'), findsOneWidget);
        expect(find.text('Numéro de téléphone'), findsNothing);

        await tester.enterText(
          find.byKey(const ValueKey('auth_name_field')),
          'Ulrich',
        );
        await tester.enterText(
          find.byKey(const ValueKey('auth_email_field')),
          'ulrich@example.com',
        );
        await tester.enterText(
          find.byKey(const ValueKey('auth_password_field')),
          'StrongPass123',
        );
        await tester.enterText(
          find.byKey(const ValueKey('auth_confirmation_field')),
          'DifferentPass123',
        );
        await tester.ensureVisible(find.text('Créer mon compte'));
        await tester.tap(find.text('Créer mon compte'));
        await tester.pump();
        expect(
          find.text('Les mots de passe ne correspondent pas'),
          findsOneWidget,
        );
        await tester.enterText(
          find.byKey(const ValueKey('auth_confirmation_field')),
          'StrongPass123',
        );
        await tester.ensureVisible(find.byType(CheckboxListTile));
        await tester.tap(find.byType(CheckboxListTile));
        await tester.pump(const Duration(milliseconds: 150));
        await tester.ensureVisible(find.text('Créer mon compte'));
        await tester.tap(find.text('Créer mon compte'));
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 150));
        }
        expect(find.text('Vérifiez votre adresse e-mail'), findsOneWidget);
        final otpField = find.byWidgetPredicate(
          (widget) =>
              widget is TextField &&
              widget.key == const ValueKey('auth_otp_field'),
        );
        await tester.enterText(otpField, '123456');
        await tester.pump();
        expect(tester.widget<TextField>(otpField).controller!.text, '123456');
        final verifyButton = find.widgetWithText(
          FilledButton,
          'Vérifier mon adresse e-mail',
        );
        expect(verifyButton, findsOneWidget);
        expect(tester.widget<FilledButton>(verifyButton).onPressed, isNotNull);
        await tester.tap(verifyButton);
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 150));
        }
        expect(container.read(authControllerProvider).value, isNotNull);
        expect(find.text('Vérifiez votre adresse e-mail'), findsNothing);

        // Directement sur l'accueil — aucun passage par l'écran de connexion.
        expect(find.text('Reste'), findsOneWidget);
        expect(find.text('Portefeuille Test'), findsOneWidget);
        expect(find.text('Se connecter'), findsNothing);
      },
    );
    testWidgets('déconnecté et onboarding vu → directement la connexion', (
      tester,
    ) async {
      final container = ProviderContainer(
        overrides: [
          onboardingSeenProvider.overrideWith(
            () => OnboardingSeenNotifier(true),
          ),
          activeSpaceProvider.overrideWith(
            () => ActiveSpaceNotifier(ActiveSpaceNotifier.personal),
          ),
          authControllerProvider.overrideWith(() => _FakeAuthController(null)),
        ],
      );
      addTearDown(container.dispose);

      await pumpApp(tester, container);

      expect(find.text('Se connecter'), findsWidgets);
    });
  });
}

class _IntegrationApp extends ConsumerWidget {
  const _IntegrationApp();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    return localizedRouterApp(routerConfig: router, themeMode: ThemeMode.light);
  }
}

class _FakeAuthController extends AuthController {
  _FakeAuthController(this.session);

  final AuthSession? session;

  @override
  FutureOr<AuthSession?> build() async => session;

  @override
  Future<void> register({
    required String displayName,
    required String phone,
    required String password,
    String? email,
  }) async {
    // Simule une inscription réussie : l'état bascule sur la session créée.
    state = const AsyncLoading();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    state = AsyncData(
      AuthSession(
        user: const User(
          id: 'u1',
          displayName: 'Ulrich',
          phone: '+22997000000',
          currency: 'XOF',
          createdAt: null,
        ),
        accessToken: 'access-test',
        refreshToken: 'refresh-test',
      ),
    );
  }

  @override
  Future<RegistrationChallenge> requestRegistrationCode({
    required String displayName,
    required String email,
    required String password,
    required bool acceptedTerms,
  }) async => RegistrationChallenge(
    id: 'test-challenge',
    channel: 'email',
    destination: 'u***@example.com',
    expiresAt: DateTime.now().add(const Duration(minutes: 10)),
    email: email,
  );

  @override
  Future<AuthSession> verifyRegistrationCode({
    required String challengeId,
    required String code,
  }) async => const AuthSession(
    user: User(
      id: 'u1',
      displayName: 'Ulrich',
      phone: '+22997000000',
      currency: 'XOF',
      createdAt: null,
    ),
    accessToken: 'access-test',
    refreshToken: 'refresh-test',
  );
}

class _FakeWalletController extends WalletController {
  _FakeWalletController(this.wallet);

  final Wallet wallet;

  @override
  FutureOr<Wallet?> build() async => wallet;
}

class _FakeDashboardController extends DashboardController {
  @override
  Future<DashboardData?> build() async => null;
}

class _FakeTransactionsController extends TransactionsController {
  @override
  Future<TransactionsState> build() async => const TransactionsState();
}

class _FakeBudgetsController extends BudgetsController {
  @override
  Future<List<Budget>> build() async => const [];
}

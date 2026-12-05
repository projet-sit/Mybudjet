import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mybudget/features/enterprise/enterprise_setup_screen.dart';
import 'package:mybudget/features/spaces/space_selection_screen.dart';
import 'package:mybudget/l10n/app_localizations.dart';
import 'package:mybudget/models/dashboard.dart';
import 'package:mybudget/models/user.dart';
import 'package:mybudget/models/wallet.dart';
import 'package:mybudget/providers/auth_provider.dart';
import 'package:mybudget/providers/onboarding_provider.dart';
import 'package:mybudget/providers/space_provider.dart';
import 'package:mybudget/providers/transaction_provider.dart';
import 'package:mybudget/providers/wallet_provider.dart';
import 'package:mybudget/routing/app_redirect.dart';
import 'package:mybudget/routing/app_router.dart';

/// Contrôleur d’auth factice : session connectée, sans réseau.
class _FakeAuthController extends AuthController {
  _FakeAuthController(this.session);

  final AuthSession? session;

  @override
  Future<AuthSession?> build() async => session;
}

// Contrôleurs factices de l’accueil : sans eux, la navigation vers /home
// déclenche de vraies requêtes Dio qui laissent des timers en attente et
// font échouer le testWidgets (« A Timer is still pending »).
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

AuthSession _session() => AuthSession(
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

Wallet _wallet() => const Wallet(
  id: 'w1',
  userId: 'u1',
  name: 'Portefeuille Test',
  initialAmount: 100000,
  startDate: '2026-11-01',
  currency: 'XOF',
  balance: 85000,
  savingsAmount: 0,
);

/// Conteneur « connecté + onboarding vu » (le choix d’espace reste à faire,
/// sauf si [space] est fourni).
ProviderContainer _connectedContainer({String? space}) => ProviderContainer(
  overrides: [
    onboardingSeenProvider.overrideWith(() => OnboardingSeenNotifier(true)),
    authControllerProvider.overrideWith(() => _FakeAuthController(_session())),
    walletControllerProvider.overrideWith(() => _FakeWalletController(_wallet())),
    dashboardControllerProvider.overrideWith(() => _FakeDashboardController()),
    transactionsProvider.overrideWith(() => _FakeTransactionsController()),
    budgetsControllerProvider.overrideWith(() => _FakeBudgetsController()),
    if (space != null)
      activeSpaceProvider.overrideWith(() => ActiveSpaceNotifier(space)),
  ],
);

/// Routeur de test : même configuration locale que l'app (fr par défaut),
/// pour que les chaînes `tr()` des écrans s'affichent en français.
Widget _routerApp(ProviderContainer container) => MaterialApp.router(
  routerConfig: container.read(routerProvider),
  locale: const Locale('fr'),
  supportedLocales: const [Locale('fr'), Locale('en')],
  localizationsDelegates: AppLocalizations.localizationsDelegates,
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dotenv.loadFromString(
      envString: 'API_BASE_URL=http://localhost:3000/api/v1',
    );
  });

  group('SpacesState', () {
    test('parse l’état des espaces renvoyé par GET /spaces', () {
      final state = SpacesState.fromJson({
        'lastSpace': 'enterprise',
        'spaces': [
          {'type': 'personal', 'enabled': true, 'configured': true},
          {
            'type': 'enterprise',
            'enabled': true,
            'configured': true,
            'state': 'trial',
            'trial': {'daysLeft': 14, 'active': true},
          },
        ],
      });

      expect(state.lastSpace, 'enterprise');
      expect(state.isEnterpriseConfigured, isTrue);
      expect(state.space('personal')?['enabled'], isTrue);
      expect(state.space('enterprise')?['state'], 'trial');
      expect(state.space('inconnu'), isNull);
    });

    test('entreprise non configurée → isEnterpriseConfigured à faux', () {
      final state = SpacesState.fromJson({
        'lastSpace': null,
        'spaces': [
          {'type': 'personal', 'enabled': true, 'configured': true},
          {'type': 'enterprise', 'enabled': false, 'configured': false},
        ],
      });

      expect(state.lastSpace, isNull);
      expect(state.isEnterpriseConfigured, isFalse);
    });
  });

  group('SpaceSelectionScreen (widget)', () {
    testWidgets('affiche les deux cartes et le badge d’essai 14 jours', (
      tester,
    ) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: SpaceSelectionScreen()),
        ),
      );
      await tester.pump(const Duration(seconds: 1));

      expect(
        find.text('Comment veux-tu utiliser MyBudget ?'),
        findsOneWidget,
      );
      expect(find.text('Espace personnel'), findsOneWidget);
      expect(find.text('Espace entreprise'), findsOneWidget);
      expect(find.text('Continuer'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('aucun overflow à 360×640', (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: SpaceSelectionScreen()),
        ),
      );
      await tester.pump(const Duration(seconds: 1));

      expect(tester.takeException(), isNull);
      expect(find.text('Espace personnel'), findsOneWidget);
    });
  });

  group('sélection d’espace (routeur, sans réseau)', () {
    testWidgets('choix « personnel » → espace actif + accueil', (tester) async {
      final container = _connectedContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: _routerApp(container),
        ),
      );
      await tester.pump(const Duration(seconds: 1));

      // Sans choix : la page de sélection s'affiche (même depuis /home).
      expect(
        find.text('Comment veux-tu utiliser MyBudget ?'),
        findsOneWidget,
      );

      await tester.ensureVisible(find.text('Espace personnel'));
      await tester.tap(find.text('Espace personnel'));
      await tester.pump();
      await tester.ensureVisible(find.text('Continuer'));
      await tester.tap(find.text('Continuer'));
      await tester.pump(const Duration(seconds: 1));

      expect(container.read(activeSpaceProvider), 'personal');

      // Choix mémorisé localement (prochain démarrage : plus de sélection).
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(ActiveSpaceNotifier.key), 'personal');
    });

    testWidgets('choix « entreprise » (non configurée) → configuration', (
      tester,
    ) async {
      final container = _connectedContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: _routerApp(container),
        ),
      );
      await tester.pump(const Duration(seconds: 1));

      await tester.ensureVisible(find.text('Espace entreprise'));
      await tester.tap(find.text('Espace entreprise'));
      await tester.pump();
      await tester.ensureVisible(find.text('Continuer'));
      await tester.tap(find.text('Continuer'));
      await tester.pump(const Duration(seconds: 1));

      expect(container.read(activeSpaceProvider), 'enterprise');
      // Écran de configuration entreprise (aucun profil encore).
      expect(find.byType(EnterpriseSetupScreen), findsOneWidget);
      expect(find.text('Espace entreprise'), findsOneWidget);
      expect(find.text('14 jours d’essai gratuit'), findsOneWidget);
      // Le bouton de création est plus bas dans la liste : on y descend.
      await tester.scrollUntilVisible(
        find.text('Créer mon espace entreprise'),
        240,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Créer mon espace entreprise'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('choix déjà enregistré → la sélection ne réapparaît jamais', (
      tester,
    ) async {
      final container = _connectedContainer(space: ActiveSpaceNotifier.personal);
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: _routerApp(container),
        ),
      );
      await tester.pump(const Duration(seconds: 1));

      expect(
        find.text('Comment veux-tu utiliser MyBudget ?'),
        findsNothing,
      );
    });
  });

  group('appRedirect — isolation des règles', () {
    test('les deux espaces restent accessibles après le choix', () {
      for (final space in ['/home', '/enterprise/home', '/enterprise/setup']) {
        expect(
          appRedirect(
            onboardingSeen: true,
            authLoading: false,
            loggedIn: true,
            spaceChosen: true,
            location: space,
          ),
          isNull,
        );
      }
    });

    test('espace entreprise actif : /home, /splash et /login mènent à l’espace entreprise', () {
      for (final location in ['/home', '/splash', '/login']) {
        expect(
          appRedirect(
            onboardingSeen: true,
            authLoading: false,
            loggedIn: true,
            spaceChosen: true,
            activeSpace: 'enterprise',
            location: location,
          ),
          '/enterprise/home',
          reason: '$location doit être redirigé vers l’espace entreprise',
        );
      }
    });

    test('espace entreprise actif : reste dans l’espace entreprise (pas de redirection en boucle)', () {
      for (final location in [
        '/enterprise/home',
        '/enterprise/subscription',
        '/enterprise/settings',
      ]) {
        expect(
          appRedirect(
            onboardingSeen: true,
            authLoading: false,
            loggedIn: true,
            spaceChosen: true,
            activeSpace: 'enterprise',
            location: location,
          ),
          isNull,
        );
      }
    });

    test('espace personnel actif : /home ne redirige pas vers l’entreprise', () {
      expect(
        appRedirect(
          onboardingSeen: true,
          authLoading: false,
          loggedIn: true,
          spaceChosen: true,
          activeSpace: 'personal',
          location: '/home',
        ),
        isNull,
      );
    });

    test('choix déjà fait : la sélection d’espace ne réapparaît jamais', () {
      expect(
        appRedirect(
          onboardingSeen: true,
          authLoading: false,
          loggedIn: true,
          spaceChosen: true,
          activeSpace: 'enterprise',
          location: '/space-selection',
        ),
        '/enterprise/home',
      );
      expect(
        appRedirect(
          onboardingSeen: true,
          authLoading: false,
          loggedIn: true,
          spaceChosen: true,
          activeSpace: 'personal',
          location: '/space-selection',
        ),
        '/home',
      );
    });

    test('aucun choix d’espace : la sélection s’impose avant tout accès', () {
      expect(
        appRedirect(
          onboardingSeen: true,
          authLoading: false,
          loggedIn: true,
          spaceChosen: false,
          location: '/home',
        ),
        '/space-selection',
      );
      expect(
        appRedirect(
          onboardingSeen: true,
          authLoading: false,
          loggedIn: true,
          spaceChosen: false,
          location: '/space-selection',
        ),
        isNull,
      );
    });

    test('déconnecté : la sélection d’espace protégée renvoie à la connexion', () {
      expect(
        appRedirect(
          onboardingSeen: true,
          authLoading: false,
          loggedIn: false,
          location: '/space-selection',
        ),
        '/login',
      );
    });

    test('restauration de session : la sélection d’espace attend sans clignotement', () {
      expect(
        appRedirect(
          onboardingSeen: true,
          authLoading: true,
          loggedIn: false,
          location: '/space-selection',
        ),
        isNull,
      );
    });
  });
}

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mybudget/features/shell/main_shell.dart';
import 'package:mybudget/l10n/app_localizations.dart';
import 'package:mybudget/models/dashboard.dart';
import 'package:mybudget/models/notification.dart';
import 'package:mybudget/models/user.dart';
import 'package:mybudget/models/wallet.dart';
import 'package:mybudget/providers/auth_provider.dart';
import 'package:mybudget/providers/onboarding_provider.dart';
import 'package:mybudget/providers/period_summary_provider.dart';
import 'package:mybudget/providers/space_provider.dart';
import 'package:mybudget/providers/notification_provider.dart';
import 'package:mybudget/providers/transaction_provider.dart';
import 'package:mybudget/providers/wallet_provider.dart';
import 'package:mybudget/routing/app_redirect.dart';
import 'package:mybudget/routing/app_router.dart';
import 'package:mybudget/services/api_client.dart';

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

class _FakeNotificationController extends NotificationController {
  @override
  Future<NotificationInbox> build() async => const NotificationInbox();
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
    walletControllerProvider.overrideWith(
      () => _FakeWalletController(_wallet()),
    ),
    dashboardControllerProvider.overrideWith(() => _FakeDashboardController()),
    transactionsProvider.overrideWith(() => _FakeTransactionsController()),
    budgetsControllerProvider.overrideWith(() => _FakeBudgetsController()),
    periodSummaryProvider.overrideWith((ref) async => null),
    notificationControllerProvider.overrideWith(
      () => _FakeNotificationController(),
    ),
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

  group('restauration de l’espace actif', () {
    test(
      'la fin de l’inscription mémorise le personnel avant la session',
      () async {
        final container = _connectedContainer();
        addTearDown(container.dispose);

        await container
            .read(authControllerProvider.notifier)
            .completeRegistration(_session());

        expect(container.read(activeSpaceProvider), 'personal');
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString(ActiveSpaceNotifier.key), 'personal');
      },
    );

    test(
      'la synchronisation ne remplace pas un choix local entreprise',
      () async {
        final server = InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.path.endsWith('/spaces')) {
              handler.resolve(
                Response<dynamic>(
                  requestOptions: options,
                  data: {
                    'data': {
                      'lastSpace': 'personal',
                      'spaces': [
                        {
                          'type': 'personal',
                          'enabled': true,
                          'configured': true,
                        },
                      ],
                    },
                  },
                  statusCode: 200,
                ),
              );
            } else {
              handler.next(options);
            }
          },
        );
        ApiClient.instance.dio.interceptors.add(server);
        addTearDown(() => ApiClient.instance.dio.interceptors.remove(server));

        final container = ProviderContainer(
          overrides: [
            activeSpaceProvider.overrideWith(
              () => ActiveSpaceNotifier(ActiveSpaceNotifier.enterprise),
            ),
          ],
        );
        addTearDown(container.dispose);

        await container.read(spacesProvider.future);

        expect(container.read(activeSpaceProvider), 'enterprise');
      },
    );
    test('conserve le choix entreprise enregistré localement', () {
      final container = _connectedContainer(
        space: ActiveSpaceNotifier.enterprise,
      );
      addTearDown(container.dispose);

      expect(container.read(activeSpaceProvider), 'enterprise');
    });
  });
  group('espace par défaut et compatibilité entreprise', () {
    testWidgets('un compte sans espace arrive au tableau de bord personnel', (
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

      expect(find.text('Comment veux-tu utiliser MyBudget ?'), findsNothing);
      expect(find.byType(MainShell), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('appRedirect — isolation des règles', () {
    test('un compte connecté sans espace arrive dans son espace personnel', () {
      for (final location in ['/home', '/splash', '/space-selection']) {
        expect(
          appRedirect(
            onboardingSeen: true,
            authLoading: false,
            loggedIn: true,
            spaceChosen: false,
            location: location,
          ),
          location == '/home' ? isNull : '/home',
          reason: '$location doit mener à l’accueil personnel',
        );
      }
    });

    test('les deux espaces restent accessibles après le choix', () {
      for (final space in ['/home', '/enterprise/home', '/enterprise/setup']) {
        expect(
          appRedirect(
            onboardingSeen: true,
            authLoading: false,
            loggedIn: true,
            spaceChosen: true,
            activeSpace: space.startsWith('/enterprise')
                ? 'enterprise'
                : 'personal',
            location: space,
          ),
          isNull,
        );
      }
    });

    test(
      'espace entreprise actif : /home, /splash et /login mènent à l’espace entreprise',
      () {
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
      },
    );

    test(
      'espace entreprise actif : reste dans l’espace entreprise (pas de redirection en boucle)',
      () {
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
      },
    );

    test(
      'espace personnel actif : /home ne redirige pas vers l’entreprise',
      () {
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
      },
    );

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

    test('aucun choix : l’espace personnel est la destination par défaut', () {
      expect(
        appRedirect(
          onboardingSeen: true,
          authLoading: false,
          loggedIn: true,
          spaceChosen: false,
          location: '/home',
        ),
        isNull,
      );
      expect(
        appRedirect(
          onboardingSeen: true,
          authLoading: false,
          loggedIn: true,
          spaceChosen: false,
          location: '/space-selection',
        ),
        '/home',
      );
    });

    test(
      'déconnecté : la sélection d’espace protégée renvoie à la connexion',
      () {
        expect(
          appRedirect(
            onboardingSeen: true,
            authLoading: false,
            loggedIn: false,
            location: '/space-selection',
          ),
          '/login',
        );
      },
    );

    test(
      'restauration de session : l’ancienne route de sélection attend le splash',
      () {
        expect(
          appRedirect(
            onboardingSeen: true,
            authLoading: true,
            loggedIn: false,
            location: '/space-selection',
          ),
          '/splash',
        );
      },
    );
  });
}

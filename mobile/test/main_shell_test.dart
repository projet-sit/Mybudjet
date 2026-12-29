import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mybudget/core/theme/app_theme.dart';
import 'package:mybudget/features/shell/main_shell.dart';
import 'package:mybudget/models/dashboard.dart';
import 'package:mybudget/models/user.dart';
import 'package:mybudget/models/wallet.dart';
import 'package:mybudget/providers/auth_provider.dart';
import 'package:mybudget/providers/shell_provider.dart';
import 'package:mybudget/providers/transaction_provider.dart';
import 'package:mybudget/providers/wallet_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    // Charge la vraie police Inter : sans elle, les tests utilisent la police
    // de test (Ahem, glyphes carrés) et faussent les mesures de largeur.
    final loader = FontLoader('Inter')..addFont(rootBundle.load('assets/fonts/Inter.ttf'));
    await loader.load();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dotenv.loadFromString(envString: 'API_BASE_URL=http://localhost:3000/api/v1');
  });

  AuthSession fakeSession() => AuthSession(
        user: const User(
          id: 'u1',
          displayName: 'Ulrich',
          email: 'u@example.com',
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

  Future<ProviderContainer> pumpShell(
    WidgetTester tester, {
    Size size = const Size(800, 600),
    ThemeData? theme,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(() => _FakeAuthController(fakeSession())),
        walletControllerProvider.overrideWith(() => _FakeWalletController(fakeWallet())),
        dashboardControllerProvider.overrideWith(() => _FakeDashboardController()),
        transactionsProvider.overrideWith(() => _FakeTransactionsController()),
        budgetsControllerProvider.overrideWith(() => _FakeBudgetsController()),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: theme ?? AppTheme.light,
          home: const MainShell(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('barre flottante : onglets, bouton Ajout et changement d’onglet', (
    tester,
  ) async {
    final container = await pumpShell(tester);

    expect(find.text('Accueil'), findsOneWidget);
    expect(find.text('Opérations'), findsOneWidget);
    expect(find.text('Budgets'), findsOneWidget);
    expect(find.text('Profil'), findsOneWidget);
    expect(find.bySemanticsLabel('Ajouter une opération'), findsOneWidget);
    expect(container.read(shellTabProvider), 0);

    await tester.tap(find.text('Budgets'));
    await tester.pumpAndSettle();

    expect(container.read(shellTabProvider), 2);
    // Libellé de l'onglet + titre de l'écran Budgets désormais visible.
    expect(find.text('Budgets'), findsNWidgets(2));

    await tester.tap(find.text('Profil'));
    await tester.pumpAndSettle();
    expect(container.read(shellTabProvider), 3);
    expect(find.text('Profil'), findsNWidgets(2));
  });

  testWidgets('aucun débordement sur petit écran, thèmes clair et sombre', (
    tester,
  ) async {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      await tester.pumpWidget(const SizedBox.shrink());
      final container = await pumpShell(
        tester,
        size: const Size(320, 568),
        theme: theme,
      );
      expect(tester.takeException(), isNull);

      for (final label in ['Opérations', 'Budgets', 'Profil', 'Accueil']) {
        await tester.tap(find.text(label).first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      expect(container.read(shellTabProvider), 0);
    }
  });
}

class _FakeAuthController extends AuthController {
  _FakeAuthController(this.session);

  final AuthSession? session;

  @override
  FutureOr<AuthSession?> build() async => session;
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

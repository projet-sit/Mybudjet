import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mybudget/features/profile/profile_screen.dart';
import 'package:mybudget/l10n/app_localizations.dart';
import 'package:mybudget/models/user.dart';
import 'package:mybudget/models/wallet.dart';
import 'package:mybudget/providers/app_prefs_provider.dart';
import 'package:mybudget/providers/auth_provider.dart';
import 'package:mybudget/providers/currency_provider.dart';
import 'package:mybudget/providers/profile_photo_provider.dart';
import 'package:mybudget/providers/wallet_provider.dart';

class _TestAuthController extends AuthController {
  @override
  FutureOr<AuthSession?> build() => null;
}

class _TestWalletController extends WalletController {
  @override
  FutureOr<Wallet?> build() => null;
}

class _TestThemeController extends ThemeController {
  @override
  FutureOr<ThemeMode> build() => ThemeMode.system;
}

class _TestLocaleController extends LocaleController {
  @override
  FutureOr<Locale> build() => const Locale('fr');
}

class _TestProfilePhotoController extends ProfilePhotoController {
  @override
  FutureOr<String?> build() => null;
}

class _TestCurrencyController extends CurrencyController {
  @override
  CurrencyState build() => const CurrencyState(
    code: 'XOF',
    ratesUpdatedAt: null,
    ratesAreFallback: true,
  );
}

void main() {
  testWidgets(
    'groupe les réglages après les finances, sans mention entreprise',
    (tester) async {
      tester.view.physicalSize = const Size(500, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_TestAuthController.new),
            walletControllerProvider.overrideWith(_TestWalletController.new),
            themeControllerProvider.overrideWith(_TestThemeController.new),
            localeControllerProvider.overrideWith(_TestLocaleController.new),
            profilePhotoProvider.overrideWith(_TestProfilePhotoController.new),
            currencyControllerProvider.overrideWith(
              _TestCurrencyController.new,
            ),
          ],
          child: MaterialApp(
            locale: const Locale('fr'),
            supportedLocales: const [Locale('fr'), Locale('en')],
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: Scaffold(
              body: MediaQuery(
                data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
                child: const ProfileScreen(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Entreprise'), findsNothing);
      expect(find.text('Compte Personnel'), findsNothing);
      expect(find.byIcon(Icons.photo_camera), findsNothing);
      expect(find.text('Choisir dans la galerie'), findsNothing);

      final preferencesY = tester.getTopLeft(find.text('Préférences')).dy;
      final appearanceY = tester.getTopLeft(find.text('Apparence')).dy;
      final languageY = tester.getTopLeft(find.text('Langue')).dy;
      final currencyY = tester.getTopLeft(find.text('Devises')).dy;
      final accountToolsY = tester
          .getTopLeft(find.text('Compte & Outils'))
          .dy;
      final notificationsY = tester.getTopLeft(find.text('Notifications')).dy;
      final walletsY = tester.getTopLeft(find.text('Portefeuilles')).dy;
      final logoutY = tester.getTopLeft(find.text('Se déconnecter')).dy;

      expect(preferencesY, lessThan(appearanceY));
      expect(appearanceY, lessThan(languageY));
      expect(languageY, lessThan(currencyY));
      expect(currencyY, lessThan(accountToolsY));
      expect(accountToolsY, lessThan(notificationsY));
      expect(notificationsY, lessThan(walletsY));
      expect(walletsY, lessThan(logoutY));
      expect(find.text('Alertes de budget'), findsNothing);
    },
  );

  testWidgets(
    'les paramètres et la déconnexion restent accessibles en petit écran',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_TestAuthController.new),
            walletControllerProvider.overrideWith(_TestWalletController.new),
            themeControllerProvider.overrideWith(_TestThemeController.new),
            localeControllerProvider.overrideWith(_TestLocaleController.new),
            profilePhotoProvider.overrideWith(_TestProfilePhotoController.new),
            currencyControllerProvider.overrideWith(
              _TestCurrencyController.new,
            ),
          ],
          child: MaterialApp(
            locale: const Locale('fr'),
            supportedLocales: const [Locale('fr'), Locale('en')],
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: const Scaffold(body: ProfileScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView), const Offset(0, -1800));
      await tester.pumpAndSettle();
      expect(find.text('Se déconnecter'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

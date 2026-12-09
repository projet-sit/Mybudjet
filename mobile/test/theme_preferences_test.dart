import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mybudget/core/theme/app_theme.dart';
import 'package:mybudget/providers/app_prefs_provider.dart';
import 'package:mybudget/providers/auth_provider.dart';
import 'package:mybudget/models/user.dart';
import 'package:mybudget/services/cache_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SignedInController extends AuthController {
  _SignedInController(this.userId);

  final String userId;

  @override
  Future<AuthSession?> build() async => AuthSession(
    user: User(id: userId, displayName: userId, currency: 'XOF'),
    accessToken: 'access',
    refreshToken: 'refresh',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('dark surfaces use true black and near-black layers', () {
    expect(AppTheme.dark.scaffoldBackgroundColor, const Color(0xFF000000));
    expect(AppTheme.dark.colorScheme.surface, const Color(0xFF0A0A0A));
  });

  test('theme mode and locale preferences persist', () async {
    SharedPreferences.setMockInitialValues({'theme_dark': true});
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(
      await container.read(themeControllerProvider.future),
      ThemeMode.dark,
    );
    await container
        .read(themeControllerProvider.notifier)
        .setMode(ThemeMode.system);
    expect(
      (await container.read(localeControllerProvider.future)).languageCode,
      'fr',
    );
    await container.read(localeControllerProvider.notifier).setLanguage('en');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('theme_mode'), 'system');
    expect(prefs.getString('app_locale'), 'en');
  });

  test(
    'legacy device theme migrates once to the first signed-in user',
    () async {
      SharedPreferences.setMockInitialValues({'theme_dark': true});
      final firstUser = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => _SignedInController('user-1'),
          ),
        ],
      );
      addTearDown(firstUser.dispose);
      await firstUser.read(authControllerProvider.future);

      expect(
        await firstUser.read(themeControllerProvider.future),
        ThemeMode.dark,
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('theme_mode_user-1'), 'dark');
      expect(prefs.containsKey('theme_dark'), isFalse);

      final secondUser = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => _SignedInController('user-2'),
          ),
        ],
      );
      addTearDown(secondUser.dispose);
      expect(
        await secondUser.read(themeControllerProvider.future),
        ThemeMode.light,
      );
    },
  );

  test(
    'legacy locale and alert preferences migrate to the first account',
    () async {
      SharedPreferences.setMockInitialValues({
        'app_locale': 'en',
        'budget_alerts': false,
      });
      final firstUser = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => _SignedInController('user-1'),
          ),
        ],
      );
      addTearDown(firstUser.dispose);
      await firstUser.read(authControllerProvider.future);

      expect(
        (await firstUser.read(localeControllerProvider.future)).languageCode,
        'en',
      );
      expect(await firstUser.read(alertsEnabledProvider.future), isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('app_locale_user-1'), 'en');
      expect(prefs.getBool('budget_alerts_user-1'), isFalse);
      expect(prefs.containsKey('app_locale'), isFalse);
      expect(prefs.containsKey('budget_alerts'), isFalse);

      final secondUser = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => _SignedInController('user-2'),
          ),
        ],
      );
      addTearDown(secondUser.dispose);
      await secondUser.read(authControllerProvider.future);
      expect(
        (await secondUser.read(localeControllerProvider.future)).languageCode,
        'fr',
      );
      expect(await secondUser.read(alertsEnabledProvider.future), isTrue);
    },
  );

  test('clearing financial caches keeps account-scoped preferences', () async {
    SharedPreferences.setMockInitialValues({
      'theme_mode_user-1': 'dark',
      'app_locale_user-1': 'en',
      'budget_alerts_user-1': false,
      'cache_dashboard_wallet-1': '{}',
    });

    await CacheService.instance.clearAllCaches();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('theme_mode_user-1'), 'dark');
    expect(prefs.getString('app_locale_user-1'), 'en');
    expect(prefs.getBool('budget_alerts_user-1'), false);
    expect(prefs.containsKey('cache_dashboard_wallet-1'), isFalse);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mybudget/core/theme/app_theme.dart';
import 'package:mybudget/features/notifications/notifications_screen.dart';
import 'package:mybudget/models/notification.dart';
import 'package:mybudget/providers/notification_provider.dart';

import 'helpers/localized_app.dart';

class _FakeNotificationController extends NotificationController {
  _FakeNotificationController(this.inbox);

  NotificationInbox inbox;

  @override
  Future<NotificationInbox> build() async => inbox;

  @override
  Future<void> refresh() async => state = AsyncData(inbox);

  @override
  Future<void> markRead(String id) async {
    final items = inbox.items
        .map(
          (item) => item.id == id
              ? item.copyWith(readAt: DateTime(2026, 12, 8))
              : item,
        )
        .toList();
    inbox = NotificationInbox(
      items: items,
      unreadCount: items.where((item) => !item.isRead).length,
    );
    state = AsyncData(inbox);
  }

  @override
  Future<void> remove(String id) async {
    final items = inbox.items.where((item) => item.id != id).toList();
    inbox = NotificationInbox(
      items: items,
      unreadCount: items.where((item) => !item.isRead).length,
    );
    state = AsyncData(inbox);
  }
}

FinancialNotification _notification() => FinancialNotification(
  id: 'notification-1',
  walletId: 'wallet-1',
  budgetId: 'budget-1',
  periodType: 'monthly',
  periodStart: '2026-12-01',
  periodEnd: '2026-12-31',
  threshold: 75,
  severity: 'warning',
  title: 'Budget bientôt atteint',
  message: 'Trois quarts du budget sont utilisés.',
  createdAt: DateTime(2026, 12, 8, 10),
);

Widget _harness(ProviderContainer container) => UncontrolledProviderScope(
  container: container,
  child: localizedApp(
    theme: AppTheme.light,
    home: const NotificationsScreen(),
  ),
);

void main() {
  setUpAll(() async => initializeDateFormatting('fr_FR'));

  testWidgets('inbox vide affiche un état explicite', (tester) async {
    final container = ProviderContainer(
      overrides: [
        notificationControllerProvider.overrideWith(
          () => _FakeNotificationController(const NotificationInbox()),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(_harness(container));
    await tester.pumpAndSettle();

    expect(find.text('Aucune notification pour le moment'), findsOneWidget);
  });

  testWidgets('toucher une alerte la marque comme lue', (tester) async {
    final inbox = NotificationInbox(items: [_notification()], unreadCount: 1);
    final controller = _FakeNotificationController(inbox);
    final container = ProviderContainer(
      overrides: [
        notificationControllerProvider.overrideWith(() => controller),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(_harness(container));
    await tester.pumpAndSettle();
    expect(find.text('1 non lue'), findsOneWidget);

    await tester.tap(find.text('Budget bientôt atteint'));
    await tester.pumpAndSettle();

    expect(find.text('Budget bientôt atteint'), findsOneWidget);
    expect(find.text('1 non lue'), findsNothing);
    expect(
      container.read(notificationControllerProvider).value!.items.single.isRead,
      isTrue,
    );
  });
}

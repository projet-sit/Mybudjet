import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/notification.dart';
import '../services/api_client.dart';
import '../services/notification_repository.dart';
import '../services/notification_socket_service.dart';
import 'auth_provider.dart';

class NotificationController extends AsyncNotifier<NotificationInbox> {
  @override
  Future<NotificationInbox> build() async {
    final auth = ref.watch(authControllerProvider);
    final session = auth.value;
    if (session == null) {
      unawaited(NotificationSocketService.instance.disconnect());
      return const NotificationInbox();
    }

    NotificationSocketService.instance.connect(
      tokenProvider: () async {
        return ApiClient.instance.accessToken;
      },
      onNotifications: _receive,
      onConnected: () => unawaited(refresh()),
    );
    ref.onDispose(
      () => unawaited(NotificationSocketService.instance.disconnect()),
    );
    return NotificationRepository.instance.list();
  }

  Future<void> refresh() async {
    try {
      state = AsyncData(await NotificationRepository.instance.list());
    } catch (error, stack) {
      if (state.value == null) state = AsyncError(error, stack);
    }
  }

  Future<void> markRead(String id) async {
    await NotificationRepository.instance.markRead(id);
    await refresh();
  }

  Future<void> remove(String id) async {
    await NotificationRepository.instance.delete(id);
    await refresh();
  }

  void _receive(List<FinancialNotification> incoming) {
    final current = state.value;
    if (current == null) {
      unawaited(refresh());
      return;
    }
    final known = current.items.map((item) => item.id).toSet();
    final additions = incoming
        .where((item) => !known.contains(item.id))
        .toList();
    if (additions.isEmpty) return;
    final items = [...additions, ...current.items]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    state = AsyncData(
      NotificationInbox(
        items: items,
        unreadCount:
            current.unreadCount +
            additions.where((item) => !item.isRead).length,
      ),
    );
  }
}

final notificationControllerProvider =
    AsyncNotifierProvider<NotificationController, NotificationInbox>(
      NotificationController.new,
      retry: (_, _) => null,
    );

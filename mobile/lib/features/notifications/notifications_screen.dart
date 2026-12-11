import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_theme.dart';
import '../../l10n/ui_copy.dart';
import '../../providers/notification_provider.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(notificationControllerProvider);
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(uiCopy(context, 'Notifications')),
        actions: [
          if ((state.value?.unreadCount ?? 0) > 0)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(
                child: Text(
                  uiCopy(context, '${state.value!.unreadCount} non lue${state.value!.unreadCount > 1 ? 's' : ''}', english: '${state.value!.unreadCount} unread'),
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
              ),
            ),
        ],
      ),
      body: state.when(
        skipLoadingOnReload: true,
        skipLoadingOnRefresh: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(uiCopy(context, 'Historique des notifications indisponible.')),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () => ref
                      .read(notificationControllerProvider.notifier)
                      .refresh(),
                  icon: const Icon(Icons.refresh),
                  label: Text(uiCopy(context, 'Réessayer')),
                ),
              ],
            ),
          ),
        ),
        data: (inbox) => inbox.items.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.notifications_none,
                        size: 48,
                        color: scheme.primary,
                      ),
                      const SizedBox(height: 12),
                      Text(uiCopy(context, 'Aucune notification pour le moment')),
                      const SizedBox(height: 6),
                      Text(
                        uiCopy(context, 'Les alertes de budget apparaîtront ici et se mettront à jour en temps réel.'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              )
            : RefreshIndicator(
                onRefresh: () =>
                    ref.read(notificationControllerProvider.notifier).refresh(),
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  itemCount: inbox.items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final item = inbox.items[index];
                    final color = _severityColor(item.severity, scheme);
                    return Card(
                      child: ListTile(
                        onTap: item.isRead
                            ? null
                            : () => ref
                                  .read(notificationControllerProvider.notifier)
                                  .markRead(item.id),
                        leading: CircleAvatar(
                          backgroundColor: color.withValues(alpha: 0.12),
                          foregroundColor: color,
                          child: Icon(_severityIcon(item.severity)),
                        ),
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                item.title,
                                style: TextStyle(
                                  fontWeight: item.isRead
                                      ? FontWeight.w600
                                      : FontWeight.w800,
                                ),
                              ),
                            ),
                            if (!item.isRead)
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: scheme.primary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                          ],
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(item.message),
                              const SizedBox(height: 5),
                              Text(
                                DateFormat(
                                  'd MMM yyyy · HH:mm',
                                  'fr_FR',
                                ).format(item.createdAt),
                                style: TextStyle(
                                  fontSize: 11,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        trailing: PopupMenuButton<String>(
                          tooltip: uiCopy(context, 'Actions'),
                          onSelected: (action) async {
                            if (action == 'read') {
                              await ref
                                  .read(notificationControllerProvider.notifier)
                                  .markRead(item.id);
                            } else if (action == 'delete' && context.mounted) {
                              final confirmed = await showDialog<bool>(
                                context: context,
                                builder: (dialog) => AlertDialog(
                                  title: Text(
                                    uiCopy(dialog, 'Supprimer cette notification ?'),
                                  ),
                                  content: Text(
                                    uiCopy(dialog, 'Cette action est définitive.'),
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.pop(dialog, false),
                                      child: Text(uiCopy(dialog, 'Annuler')),
                                    ),
                                    FilledButton(
                                      onPressed: () =>
                                          Navigator.pop(dialog, true),
                                      child: Text(uiCopy(dialog, 'Supprimer')),
                                    ),
                                  ],
                                ),
                              );
                              if (confirmed == true && context.mounted) {
                                await ref
                                    .read(
                                      notificationControllerProvider.notifier,
                                    )
                                    .remove(item.id);
                              }
                            }
                          },
                          itemBuilder: (menuContext) => [
                            if (!item.isRead)
                              PopupMenuItem(
                                value: 'read',
                                child: Text(uiCopy(menuContext, 'Marquer comme lue')),
                              ),
                              PopupMenuItem(
                              value: 'delete',
                                child: Text(uiCopy(menuContext, 'Supprimer')),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
      ),
    );
  }

  Color _severityColor(String severity, ColorScheme scheme) =>
      switch (severity) {
        'info' => scheme.primary,
        'warning' => AppColors.warningText(scheme.brightness),
        'important' => const Color(0xFFEA580C),
        'reached' || 'exceeded' => scheme.error,
        _ => scheme.primary,
      };

  IconData _severityIcon(String severity) => switch (severity) {
    'info' => Icons.info_outline,
    'warning' => Icons.warning_amber_outlined,
    'important' => Icons.priority_high_rounded,
    'reached' || 'exceeded' => Icons.error_outline,
    _ => Icons.notifications_outlined,
  };
}

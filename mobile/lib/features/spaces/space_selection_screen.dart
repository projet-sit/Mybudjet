import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../providers/space_provider.dart';

class SpaceSelectionScreen extends ConsumerStatefulWidget {
  const SpaceSelectionScreen({super.key});

  @override
  ConsumerState<SpaceSelectionScreen> createState() =>
      _SpaceSelectionScreenState();
}

class _SpaceSelectionScreenState extends ConsumerState<SpaceSelectionScreen> {
  String? _selected;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _selected = ref.read(activeSpaceProvider);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Choisir un espace')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Comment veux-tu utiliser MyBudget ?',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 16),
          _spaceCard(
            value: 'personal',
            title: 'Espace personnel',
            description:
                'Gérer tes revenus, dépenses, budgets et objectifs d’épargne.',
            icon: Icons.account_balance_wallet_outlined,
            scheme: scheme,
          ),
          const SizedBox(height: 12),
          _spaceCard(
            value: 'enterprise',
            title: 'Espace entreprise',
            description:
                'Gérer la trésorerie, les devis et les factures de ton activité.',
            icon: Icons.business_outlined,
            scheme: scheme,
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _saving || _selected == null ? null : _continue,
            child: _saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Continuer'),
          ),
        ],
      ),
    );
  }

  Widget _spaceCard({
    required String value,
    required String title,
    required String description,
    required IconData icon,
    required ColorScheme scheme,
  }) {
    final selected = _selected == value;
    return Card(
      color: selected ? scheme.primaryContainer : scheme.surface,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() => _selected = value),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(icon, color: AppColors.deepGreen, size: 30),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      description,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              Icon(
                selected ? Icons.radio_button_checked : Icons.radio_button_off,
                color: selected ? scheme.primary : scheme.outline,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _continue() async {
    final selected = _selected;
    if (selected == null) return;
    setState(() => _saving = true);
    SpacesState? state;
    await ref.read(activeSpaceProvider.notifier).set(selected);
    try {
      state = await ref.read(spacesProvider.notifier).select(selected);
    } catch (_) {
      // Le choix local est conservé et sera resynchronisé quand le réseau revient.
    }
    if (!mounted) return;
    setState(() => _saving = false);
    if (selected == 'personal') {
      context.go('/home');
    } else {
      final configured = state?.isEnterpriseConfigured ?? false;
      context.go(configured ? '/enterprise/home' : '/enterprise/setup');
    }
  }
}

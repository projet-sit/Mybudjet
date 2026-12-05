import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Paramètres généraux du compte (communs personnel & entreprise).
/// Navigué depuis ProfileScreen via context.go('/account/settings’).
class GeneralAccountSettingsScreen extends ConsumerWidget {
  const GeneralAccountSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Paramètres du compte')),
      body: const Center(child: Text('Écran de paramètres du compte')),
    );
  }
}
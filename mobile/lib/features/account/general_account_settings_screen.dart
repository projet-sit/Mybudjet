import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/ui_copy.dart';

/// Paramètres généraux du compte (communs personnel & entreprise).
/// Navigué depuis ProfileScreen via context.go('/account/settings’).
class GeneralAccountSettingsScreen extends ConsumerWidget {
  const GeneralAccountSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: Text(uiCopy(context, 'Paramètres du compte'))),
      body: Center(child: Text(uiCopy(context, 'Écran de paramètres du compte'))),
    );
  }
}

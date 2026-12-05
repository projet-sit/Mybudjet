import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../providers/space_provider.dart';
import 'enterprise_models.dart';
import 'enterprise_repository.dart';

/// Première configuration de l'espace entreprise (après le choix « Mon
/// entreprise » sur la page de sélection).
///
/// Enregistre le profil via `PUT /enterprise/profile` — c'est ce qui active
/// l'essai gratuit de 14 jours côté serveur — puis bascule vers le tableau
/// de bord entreprise (`/enterprise/home`).
class EnterpriseSetupScreen extends ConsumerStatefulWidget {
  const EnterpriseSetupScreen({super.key});

  @override
  ConsumerState<EnterpriseSetupScreen> createState() =>
      _EnterpriseSetupScreenState();
}

class _EnterpriseSetupScreenState extends ConsumerState<EnterpriseSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _address = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _ifu = TextEditingController();
  final _rccm = TextEditingController();
  bool _saving = false;
  String _sector = '';
  String _country = 'BJ';
  String _size = 'independant';

  bool get _english => Localizations.localeOf(context).languageCode == 'en';
  String tr(String fr, String en) => _english ? en : fr;

  static const _sectors = <String, String>{
    'Commerce de détail': 'Retail trade',
    'Commerce de gros': 'Wholesale trade',
    'Services': 'Services',
    'Restauration': 'Food service',
    'Transport et livraison': 'Transport and delivery',
    'Bâtiment et travaux': 'Construction',
    'Santé': 'Healthcare',
    'Éducation et formation': 'Education and training',
    'Beauté et coiffure': 'Beauty and hairdressing',
    'Informatique et numérique': 'IT and digital',
    'Agriculture et élevaje': 'Agriculture and livestock',
    'Autre activité': 'Other activity',
  };

  static const _countries = <String, String>{
    'BJ': 'Bénin',
    'TG': 'Togo',
    'CI': 'Côte d’Ivoire',
    'BF': 'Burkina Faso',
    'NE': 'Niger',
    'ML': 'Mali',
    'SN': 'Sénégal',
    'CM': 'Cameroun',
    'GA': 'Gabon',
    'CG': 'République du Congo',
    'GW': 'Guinée-Bissau',
    'GN': 'Guinée',
    'MR': 'Mauritanie',
    'CD': 'RD Congo',
  };

  static const _sizes = <String, String>{
    'independant': 'Indépendant / solo',
    'micro': 'Micro-entreprise (1–4)',
    'petite': 'Petite entreprise (5–9)',
    'moyenne': 'Moyenne entreprise (10–49)',
    'grande': 'Grande entreprise (50+)',
  };

  @override
  void dispose() {
    for (final controller in [_name, _address, _phone, _email, _ifu, _rccm]) {
      controller.dispose();
    }
    super.dispose();
  }

  /// « Plus tard » : bascule vers l'espace personnel (choix local immédiat,
  /// synchronisation serveur en best-effort) sans perdre la possibilité de
  /// revenir configurer l'entreprise plus tard.
  Future<void> _laterInPersonal() async {
    await ref.read(activeSpaceProvider.notifier).set(
      ActiveSpaceNotifier.personal,
    );
    try {
      await ref.read(spacesProvider.notifier).select(
        ActiveSpaceNotifier.personal,
      );
    } catch (_) {
      // Hors ligne : le choix local suffit, le serveur sera resynchronisé
      // au prochain appel à GET /spaces.
    }
    if (!mounted) return;
    context.go('/home');
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await EnterpriseRepository.instance.saveProfile(
        EnterpriseProfile(
          name: _name.text.trim(),
          address: _address.text.trim(),
          phone: _phone.text.trim(),
          email: _email.text.trim(),
          taxId: _ifu.text.trim(),
          registrationId: _rccm.text.trim(),
          sector: _sector,
          countryCode: _country,
          companySize: _size,
        ),
      );
      // Essai activé : on revalide l'état des espaces (état trial) puis on
      // entre dans l'espace entreprise.
      await ref
          .read(activeSpaceProvider.notifier)
          .set(ActiveSpaceNotifier.enterprise);
      await ref.read(spacesProvider.notifier).refresh();
      if (!mounted) return;
      context.go('/enterprise/home');
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'Enregistrement impossible. Vérifie ta connexion et réessaie.',
                'Could not save. Check your connection and try again.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: AppColors.offWhite,
      appBar: AppBar(title: Text(tr('Espace entreprise', 'Business space'))),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            // Bandeau d'accueil + essai gratuit.
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.deepGreenLight, AppColors.deepGreenDark],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr('Bienvenue dans votre espace pro', 'Welcome to your pro space'),
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    tr(
                      'Renseignez votre activité pour activer vos 14 jours d’essai gratuit. '
                      'Vos données restent les vôtres, même après l’essai.',
                      'Describe your business to activate your 14-day free trial. '
                      'Your data stays yours, even after the trial.',
                    ),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Colors.white.withValues(alpha: 0.92),
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.workspace_premium_outlined,
                          size: 16,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          tr('14 jours d’essai gratuit', '14-day free trial'),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Text(
              tr('Votre activité', 'Your business'),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: AppColors.textDark,
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: tr('Nom de l’entreprise *', 'Business name *'),
                border: const OutlineInputBorder(),
                filled: true,
                fillColor: Colors.white,
              ),
              validator: (value) =>
                  (value == null || value.trim().isEmpty)
                  ? tr('Champ obligatoire', 'Required field')
                  : null,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _sector.isEmpty ? null : _sector,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: tr('Secteur d’activité *', 'Industry *'),
                border: const OutlineInputBorder(),
                filled: true,
                fillColor: Colors.white,
              ),
              items: [
                DropdownMenuItem(
                  value: '',
                  child: Text(tr('Sélectionner…', 'Select…')),
                ),
                for (final entry in _sectors.entries)
                  DropdownMenuItem(
                    value: entry.key,
                    child: Text(tr(entry.key, entry.value)),
                  ),
              ],
              onChanged: (value) => setState(() => _sector = value ?? ''),
              validator: (value) =>
                  (value == null || value.isEmpty)
                  ? tr('Secteur requis', 'Industry required')
                  : null,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _country,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: tr('Pays', 'Country'),
                      border: const OutlineInputBorder(),
                      filled: true,
                      fillColor: Colors.white,
                    ),
                    items: [
                      for (final entry in _countries.entries)
                        DropdownMenuItem(
                          value: entry.key,
                          child: Text(entry.value),
                        ),
                    ],
                    onChanged: (value) =>
                        setState(() => _country = value ?? 'BJ'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _size,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: tr('Taille', 'Size'),
                      border: const OutlineInputBorder(),
                      filled: true,
                      fillColor: Colors.white,
                    ),
                    items: [
                      for (final entry in _sizes.entries)
                        DropdownMenuItem(
                          value: entry.key,
                          child: Text(
                            tr(entry.value, entry.value),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) =>
                        setState(() => _size = value ?? 'independant'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              tr('Coordonnées (facultatif)', 'Contact details (optional)'),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: AppColors.textDark,
              ),
            ),
            const SizedBox(height: 12),
            _field(_address, tr('Adresse', 'Address'), maxLines: 2),
            Row(
              children: [
                Expanded(
                  child: _field(
                    _phone,
                    tr('Téléphone', 'Phone'),
                    keyboard: TextInputType.phone,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _field(
                    _email,
                    'E-mail',
                    keyboard: TextInputType.emailAddress,
                  ),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(child: _field(_ifu, 'IFU')),
                const SizedBox(width: 10),
                Expanded(child: _field(_rccm, 'RCCM')),
              ],
            ),
            const SizedBox(height: 24),
            SizedBox(
              height: 52,
              child: FilledButton(
                onPressed: _saving ? null : _save,
                style: FilledButton.styleFrom(
                  backgroundColor: scheme.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                child: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        tr('Créer mon espace entreprise', 'Create my business space'),
                      ),
              ),
            ),
            const SizedBox(height: 10),
            Center(
              child: TextButton(
                onPressed: _saving ? null : _laterInPersonal,
                child: Text(
                  tr(
                    'Plus tard, continuer en personnel',
                    'Later, continue with personal',
                  ),
                  style: const TextStyle(color: AppColors.textMuted),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    int maxLines = 1,
    TextInputType? keyboard,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: keyboard,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        filled: true,
        fillColor: Colors.white,
      ),
    ),
  );
}

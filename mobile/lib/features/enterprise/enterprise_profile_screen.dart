import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'enterprise_models.dart';
import 'enterprise_repository.dart';

class EnterpriseProfileScreen extends StatefulWidget {
  const EnterpriseProfileScreen({super.key});

  @override
  State<EnterpriseProfileScreen> createState() =>
      _EnterpriseProfileScreenState();
}

class _EnterpriseProfileScreenState extends State<EnterpriseProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _address = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _ifu = TextEditingController();
  final _rccm = TextEditingController();
  final _paymentReference = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  bool _english = false;
  bool _mtn = true;
  bool _moov = false;
  bool _celtiis = false;
  bool _transfer = false;
  bool _cash = true;
  String _template = 'modern';
  String _accent = '#176B5B';
  String _language = 'fr';
  String _currency = 'XOF';
  String? _logoData;

  String tr(String fr, String en) => _english ? en : fr;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final controller in [
      _name,
      _address,
      _phone,
      _email,
      _ifu,
      _rccm,
      _paymentReference,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final profile = await EnterpriseRepository.instance.getProfile();
      if (profile != null) {
        _name.text = profile.name;
        _address.text = profile.address;
        _phone.text = profile.phone;
        _email.text = profile.email;
        _ifu.text = profile.taxId;
        _rccm.text = profile.registrationId;
        _logoData = profile.logoData;
        _template = profile.template;
        _accent = profile.accentColor;
        _language = profile.language;
        _currency = profile.currency;
        _mtn = profile.acceptedPayments.any(
          (p) => p['type'] == 'Mobile Money MTN',
        );
        _moov = profile.acceptedPayments.any(
          (p) => p['type'] == 'Mobile Money Moov',
        );
        _celtiis = profile.acceptedPayments.any(
          (p) => p['type'] == 'Mobile Money Celtiis',
        );
        _transfer = profile.acceptedPayments.any(
          (p) => p['type'] == 'Virement',
        );
        _cash = profile.acceptedPayments.any((p) => p['type'] == 'Espèces');
        final first = profile.acceptedPayments.firstWhere(
          (p) => (p['reference'] as String? ?? '').isNotEmpty,
          orElse: () => const {},
        );
        _paymentReference.text = first['reference'] as String? ?? '';
      }
    } catch (_) {
      // The form remains available; saving reports any connectivity error.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickLogo() async {
    final image = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 82,
      maxWidth: 900,
      maxHeight: 900,
    );
    if (image == null) return;
    final bytes = await image.readAsBytes();
    if (bytes.length > 130000) {
      if (mounted) {
        _message(
          tr(
            'Image trop volumineuse (maximum 130 Ko).',
            'Image is too large (130 KB maximum).',
          ),
        );
      }
      return;
    }
    final suffix = image.name.toLowerCase().endsWith('.png') ? 'png' : 'jpeg';
    if (mounted) {
      setState(
        () => _logoData = 'data:image/$suffix;base64,${base64Encode(bytes)}',
      );
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final choices = <Map<String, dynamic>>[];
    for (final choice in [
      (_mtn, 'Mobile Money MTN'),
      (_moov, 'Mobile Money Moov'),
      (_celtiis, 'Mobile Money Celtiis'),
      (_transfer, 'Virement'),
      (_cash, 'Espèces'),
    ]) {
      if (choice.$1) {
        choices.add({
          'type': choice.$2,
          'reference': _paymentReference.text.trim(),
        });
      }
    }
    try {
      final result = await EnterpriseRepository.instance.saveProfile(
        EnterpriseProfile(
          name: _name.text.trim(),
          address: _address.text.trim(),
          phone: _phone.text.trim(),
          email: _email.text.trim(),
          taxId: _ifu.text.trim(),
          registrationId: _rccm.text.trim(),
          logoData: _logoData,
          template: _template,
          accentColor: _accent,
          language: _language,
          currency: _currency,
          acceptedPayments: choices,
        ),
      );
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } catch (error) {
      if (mounted) {
        _message(
          tr(
            'Enregistrement impossible. Vérifie ta connexion et réessaie.',
            'Could not save. Check your connection and try again.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _message(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  @override
  Widget build(BuildContext context) {
    _english = Localizations.localeOf(context).languageCode == 'en';
    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: Text(tr('Entreprise', 'Business'))),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(tr('Profil entreprise', 'Business profile'))),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              tr('Coordonnées de l’émetteur', 'Issuer details'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            _field(
              _name,
              tr('Nom de l’entreprise *', 'Business name *'),
              required: true,
            ),
            _field(_address, tr('Adresse', 'Address'), maxLines: 2),
            _field(
              _phone,
              tr('Téléphone', 'Phone'),
              keyboard: TextInputType.phone,
            ),
            _field(_email, 'E-mail', keyboard: TextInputType.emailAddress),
            Row(
              children: [
                Expanded(child: _field(_ifu, 'IFU')),
                const SizedBox(width: 10),
                Expanded(child: _field(_rccm, 'RCCM')),
              ],
            ),
            const SizedBox(height: 6),
            OutlinedButton.icon(
              onPressed: _pickLogo,
              icon: const Icon(Icons.image_outlined),
              label: Text(
                _logoData == null
                    ? tr('Ajouter un logo', 'Add a logo')
                    : tr('Changer le logo', 'Change logo'),
              ),
            ),
            if (_logoData != null)
              Row(
                children: [
                  const Icon(Icons.check_circle_outline, size: 18),
                  const SizedBox(width: 6),
                  Text(tr('Logo chargé', 'Logo loaded')),
                  TextButton(
                    onPressed: () => setState(() => _logoData = null),
                    child: Text(tr('Retirer', 'Remove')),
                  ),
                ],
              ),
            const SizedBox(height: 18),
            Text(
              tr('Paiements acceptés', 'Accepted payments'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            CheckboxListTile(
              value: _mtn,
              onChanged: (v) => setState(() => _mtn = v ?? false),
              title: const Text('Mobile Money MTN'),
              contentPadding: EdgeInsets.zero,
            ),
            CheckboxListTile(
              value: _moov,
              onChanged: (v) => setState(() => _moov = v ?? false),
              title: const Text('Mobile Money Moov'),
              contentPadding: EdgeInsets.zero,
            ),
            CheckboxListTile(
              value: _celtiis,
              onChanged: (v) => setState(() => _celtiis = v ?? false),
              title: const Text('Mobile Money Celtiis'),
              contentPadding: EdgeInsets.zero,
            ),
            CheckboxListTile(
              value: _transfer,
              onChanged: (v) => setState(() => _transfer = v ?? false),
              title: Text(tr('Virement', 'Bank transfer')),
              contentPadding: EdgeInsets.zero,
            ),
            CheckboxListTile(
              value: _cash,
              onChanged: (v) => setState(() => _cash = v ?? false),
              title: Text(tr('Espèces', 'Cash')),
              contentPadding: EdgeInsets.zero,
            ),
            if (_mtn || _moov || _celtiis || _transfer)
              _field(
                _paymentReference,
                tr(
                  'Numéro ou référence de paiement',
                  'Payment number or reference',
                ),
              ),
            const SizedBox(height: 18),
            Text(
              tr('Personnalisation', 'Customization'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            DropdownButtonFormField<String>(
              initialValue: _template,
              decoration: InputDecoration(labelText: tr('Modèle', 'Template')),
              items: [
                DropdownMenuItem(
                  value: 'classic',
                  child: Text(tr('Classique', 'Classic')),
                ),
                DropdownMenuItem(
                  value: 'modern',
                  child: Text(tr('Moderne', 'Modern')),
                ),
                DropdownMenuItem(
                  value: 'minimal',
                  child: Text(tr('Minimal', 'Minimal')),
                ),
              ],
              onChanged: (v) => setState(() => _template = v ?? 'modern'),
            ),
            const SizedBox(height: 12),
            Text(tr('Couleur d’accent', 'Accent color')),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              children: ['#176B5B', '#1D4ED8', '#7C3AED', '#9A3412']
                  .map(
                    (hex) => InkWell(
                      onTap: () => setState(() => _accent = hex),
                      child: CircleAvatar(
                        radius: 17,
                        backgroundColor: Color(
                          int.parse('FF${hex.substring(1)}', radix: 16),
                        ),
                        child: _accent == hex
                            ? const Icon(
                                Icons.check,
                                color: Colors.white,
                                size: 18,
                              )
                            : null,
                      ),
                    ),
                  )
                  .toList(),
            ),
            DropdownButtonFormField<String>(
              initialValue: _language,
              decoration: InputDecoration(
                labelText: tr('Langue du document', 'Document language'),
              ),
              items: const [
                DropdownMenuItem(value: 'fr', child: Text('Français')),
                DropdownMenuItem(value: 'en', child: Text('English')),
              ],
              onChanged: (v) => setState(() => _language = v ?? 'fr'),
            ),
            DropdownButtonFormField<String>(
              initialValue: _currency,
              decoration: InputDecoration(labelText: tr('Devise', 'Currency')),
              items: const [
                DropdownMenuItem(value: 'XOF', child: Text('FCFA — XOF')),
                DropdownMenuItem(value: 'XAF', child: Text('FCFA — XAF')),
              ],
              onChanged: (v) => setState(() => _currency = v ?? 'XOF'),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: Text(tr('Enregistrer le profil', 'Save profile')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    bool required = false,
    int maxLines = 1,
    TextInputType? keyboard,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextFormField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: keyboard,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      validator: required
          ? (value) => (value == null || value.trim().isEmpty)
                ? tr('Champ obligatoire', 'Required field')
                : null
          : null,
    ),
  );
}

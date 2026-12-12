import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/utils/password_policy.dart';
import '../../l10n/ui_copy.dart';
import '../../providers/auth_provider.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key, this.initialEmail = ''});

  final String initialEmail;

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _accepted = false;
  bool _showPassword = false;
  bool _showConfirmation = false;
  bool _busy = false;
  int _strength = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _email.text = widget.initialEmail;
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  int _passwordStrength(String value) {
    if (value.isEmpty) return 0;
    var score = 0;
    if (value.length >= 10) score++;
    if (RegExp(r'[a-z]').hasMatch(value)) score++;
    if (RegExp(r'[A-Z]').hasMatch(value)) score++;
    if (RegExp(r'\d').hasMatch(value)) score++;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(value)) score++;
    return score;
  }

  String? _validateEmail(String? value, BuildContext context) {
    final email = (value ?? '').trim();
    if (email.isEmpty) return uiCopy(context, 'Saisis ton adresse e-mail');
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(email)) {
      return uiCopy(context, 'Adresse e-mail invalide');
    }
    return null;
  }

  String? _validatePassword(String? value) {
    final message = passwordValidationError(value ?? '');
    return message == null ? null : uiCopy(context, message);
  }

  Future<void> _submit() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    if (!_accepted) {
      setState(
        () => _error = uiCopy(
          context,
          'Accepte les conditions et la politique de confidentialité pour continuer.',
        ),
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final challenge = await ref
          .read(authControllerProvider.notifier)
          .requestRegistrationCode(
            displayName: _name.text.trim(),
            email: _email.text.trim(),
            password: _password.text,
            acceptedTerms: _accepted,
          );
      // Le formulaire d'inscription est encore actif : on propose dès maintenant
      // au gestionnaire du système d'enregistrer les identifiants saisis.
      if (mounted) TextInput.finishAutofillContext(shouldSave: true);
      if (mounted) await context.push('/verify-email', extra: challenge);
    } catch (error) {
      if (mounted) {
        final message = AuthController.messageFrom(error);
        setState(
          () => _error = message.isEmpty
              ? uiCopy(
                  context,
                  'Impossible d’envoyer le code. Vérifie ta connexion et réessaie.',
                )
              : message,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = [
      scheme.error,
      Colors.deepOrange,
      Colors.amber,
      Colors.lightGreen,
      Colors.green,
    ];
    final labels = [
      '',
      uiCopy(context, 'Faible'),
      uiCopy(context, 'À renforcer'),
      uiCopy(context, 'Correct'),
      uiCopy(context, 'Bon'),
      uiCopy(context, 'Fort'),
    ];
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: _busy ? null : () => context.go('/login'),
          icon: const Icon(Icons.arrow_back),
        ),
        title: Text(uiCopy(context, 'Créer un compte')),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Form(
                key: _formKey,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 56,
                          height: 56,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: scheme.primaryContainer,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Icon(
                            Icons.person_add_alt_1_rounded,
                            color: scheme.onPrimaryContainer,
                            size: 28,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        uiCopy(context, 'Bienvenue sur MyBudget'),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        uiCopy(
                          context,
                          'Quelques informations pour commencer.',
                        ),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: 24),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          uiCopy(context, 'Tes informations'),
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        key: const ValueKey('auth_name_field'),
                        controller: _name,
                        textCapitalization: TextCapitalization.words,
                        autofillHints: const [AutofillHints.name],
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: uiCopy(context, 'Nom complet'),
                          prefixIcon: Icon(Icons.badge_outlined),
                        ),
                        validator: (value) {
                          final name = (value ?? '').trim();
                          if (name.length < 2) {
                            return uiCopy(context, 'Saisis ton nom complet');
                          }
                          if (name.length > 100) {
                            return uiCopy(context, 'Le nom est trop long');
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        key: const ValueKey('auth_email_field'),
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        textInputAction: TextInputAction.next,
                        autocorrect: false,
                        decoration: InputDecoration(
                          labelText: uiCopy(context, 'Adresse e-mail'),
                          prefixIcon: Icon(Icons.email_outlined),
                        ),
                        validator: (value) => _validateEmail(value, context),
                      ),
                      const SizedBox(height: 22),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          uiCopy(context, 'Sécurise ton compte'),
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        key: const ValueKey('auth_password_field'),
                        controller: _password,
                        obscureText: !_showPassword,
                        enableSuggestions: false,
                        autocorrect: false,
                        autofillHints: const [AutofillHints.newPassword],
                        textInputAction: TextInputAction.next,
                        onChanged: (value) => setState(
                          () => _strength = _passwordStrength(value),
                        ),
                        decoration: InputDecoration(
                          labelText: uiCopy(context, 'Mot de passe'),
                          helperText: uiCopy(
                            context,
                            '10 caractères minimum, une majuscule, une minuscule et un chiffre (72 octets maximum).',
                          ),
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            tooltip: _showPassword
                                ? uiCopy(context, 'Masquer le mot de passe')
                                : uiCopy(context, 'Afficher le mot de passe'),
                            onPressed: () =>
                                setState(() => _showPassword = !_showPassword),
                            icon: Icon(
                              _showPassword
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                            ),
                          ),
                        ),
                        validator: _validatePassword,
                      ),
                      if (_password.text.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        LinearProgressIndicator(
                          value: _strength / 5,
                          color: colors[_strength],
                          minHeight: 5,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${uiCopy(context, 'Robustesse')} : ${labels[_strength]}',
                          style: TextStyle(
                            color: colors[_strength],
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      TextFormField(
                        key: const ValueKey('auth_confirmation_field'),
                        controller: _confirmation,
                        obscureText: !_showConfirmation,
                        enableSuggestions: false,
                        autocorrect: false,
                        autofillHints: const [AutofillHints.newPassword],
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _busy ? null : _submit(),
                        decoration: InputDecoration(
                          labelText: uiCopy(
                            context,
                            'Confirmer le mot de passe',
                          ),
                          prefixIcon: const Icon(Icons.lock_reset_outlined),
                          suffixIcon: IconButton(
                            tooltip: _showConfirmation
                                ? uiCopy(
                                    context,
                                    'Masquer la confirmation du mot de passe',
                                  )
                                : uiCopy(
                                    context,
                                    'Afficher la confirmation du mot de passe',
                                  ),
                            onPressed: () => setState(
                              () => _showConfirmation = !_showConfirmation,
                            ),
                            icon: Icon(
                              _showConfirmation
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                            ),
                          ),
                        ),
                        validator: (value) => value != _password.text
                            ? uiCopy(
                                context,
                                'Les mots de passe ne correspondent pas',
                              )
                            : null,
                      ),
                      const SizedBox(height: 8),
                      CheckboxListTile(
                        key: const ValueKey('auth_terms_checkbox'),
                        value: _accepted,
                        onChanged: _busy
                            ? null
                            : (value) => setState(() {
                                _accepted = value ?? false;
                                _error = null;
                              }),
                        controlAffinity: ListTileControlAffinity.leading,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          uiCopy(
                            context,
                            "J'accepte les conditions d'utilisation et la politique de confidentialité",
                          ),
                          style: TextStyle(fontSize: 13),
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: _busy
                              ? null
                              : () => context.push('/privacy-policy'),
                          icon: const Icon(
                            Icons.privacy_tip_outlined,
                            size: 18,
                          ),
                          label: Text(
                            uiCopy(
                              context,
                              'Lire la politique de confidentialité',
                            ),
                          ),
                        ),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: scheme.error),
                        ),
                      ],
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 54,
                        child: FilledButton(
                          onPressed: _busy ? null : _submit,
                          child: _busy
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Text(uiCopy(context, 'Créer mon compte')),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: _busy ? null : () => context.go('/login'),
                        child: Text(
                          uiCopy(context, 'Déjà un compte ? Se connecter'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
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
      // Keep the autofill context open through email verification. The system
      // password manager is asked to save only after the account is activated.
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
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final colors = [
      scheme.error,
      Colors.deepOrange,
      Colors.amber,
      Colors.lightGreen,
      Colors.green,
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
    final strengthColor = colors[_strength.clamp(0, 5)];

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: _busy ? null : () => context.go('/login'),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Text(uiCopy(context, 'Créer un compte')),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Form(
                key: _formKey,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Carte d'accueil dégradée
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              AppColors.deepGreenLight,
                              AppColors.deepGreen,
                              AppColors.deepGreenDark,
                            ],
                          ),
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.deepGreen.withValues(alpha: 0.2),
                              blurRadius: 18,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.35),
                                ),
                              ),
                              child: const Icon(
                                Icons.person_add_alt_1_rounded,
                                color: Colors.white,
                                size: 24,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    uiCopy(context, 'Bienvenue sur MyBudget'),
                                    style: theme.textTheme.titleMedium?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    uiCopy(
                                      context,
                                      'Quelques informations pour commencer.',
                                    ),
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 16),

                      // Carte : informations personnelles
                      _FormCard(
                        isDark: isDark,
                        children: [
                          _SectionHeader(
                            number: '1',
                            title: uiCopy(context, 'Tes informations'),
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            key: const ValueKey('auth_name_field'),
                            controller: _name,
                            textCapitalization: TextCapitalization.words,
                            autofillHints: const [AutofillHints.name],
                            textInputAction: TextInputAction.next,
                            decoration: InputDecoration(
                              labelText: uiCopy(context, 'Nom complet'),
                              prefixIcon: Icon(
                                Icons.badge_outlined,
                                color: scheme.primary,
                              ),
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
                              prefixIcon: Icon(
                                Icons.email_outlined,
                                color: scheme.primary,
                              ),
                            ),
                            validator: (value) => _validateEmail(value, context),
                          ),
                        ],
                      ),

                      const SizedBox(height: 14),

                      // Carte : sécurité du compte
                      _FormCard(
                        isDark: isDark,
                        children: [
                          _SectionHeader(
                            number: '2',
                            title: uiCopy(context, 'Sécurise ton compte'),
                          ),
                          const SizedBox(height: 14),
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
                              helperMaxLines: 3,
                              prefixIcon: Icon(
                                Icons.lock_outline_rounded,
                                color: scheme.primary,
                              ),
                              suffixIcon: IconButton(
                                tooltip: _showPassword
                                    ? uiCopy(context, 'Masquer le mot de passe')
                                    : uiCopy(context, 'Afficher le mot de passe'),
                                onPressed: () => setState(
                                  () => _showPassword = !_showPassword,
                                ),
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
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                for (var i = 1; i <= 5; i++)
                                  Expanded(
                                    child: Container(
                                      height: 5,
                                      margin: EdgeInsets.only(right: i == 5 ? 0 : 4),
                                      decoration: BoxDecoration(
                                        color: i <= _strength
                                            ? strengthColor
                                            : scheme.outline,
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            Text(
                              '${uiCopy(context, 'Robustesse')} : ${labels[_strength.clamp(0, 5)]}',
                              style: TextStyle(
                                color: strengthColor,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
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
                              prefixIcon: Icon(
                                Icons.lock_reset_outlined,
                                color: scheme.primary,
                              ),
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
                        ],
                      ),

                      const SizedBox(height: 14),

                      // Carte : conditions & politique
                      _FormCard(
                        isDark: isDark,
                        padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
                        children: [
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
                            contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                            title: Text(
                              uiCopy(
                                context,
                                "J'accepte les conditions d'utilisation et la politique de confidentialité",
                              ),
                              style: const TextStyle(fontSize: 12.5, height: 1.35),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(left: 10, bottom: 2),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                onPressed: _busy
                                    ? null
                                    : () => context.push('/privacy-policy'),
                                icon: const Icon(
                                  Icons.privacy_tip_outlined,
                                  size: 17,
                                ),
                                label: Text(
                                  uiCopy(
                                    context,
                                    'Lire la politique de confidentialité',
                                  ),
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),

                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.error.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: scheme.error.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.error_outline_rounded,
                                size: 18,
                                color: scheme.error,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _error!,
                                  style: TextStyle(
                                    color: scheme.error,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],

                      const SizedBox(height: 16),

                      // CTA principal dégradé
                      Container(
                        height: 54,
                        decoration: BoxDecoration(
                          gradient: _busy
                              ? null
                              : const LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    AppColors.deepGreenLight,
                                    AppColors.deepGreen,
                                  ],
                                ),
                          color: _busy
                              ? scheme.primary.withValues(alpha: 0.5)
                              : null,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: _busy
                              ? null
                              : [
                                  BoxShadow(
                                    color: AppColors.deepGreen
                                        .withValues(alpha: 0.28),
                                    blurRadius: 14,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: _busy ? null : _submit,
                            child: Center(
                              child: _busy
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.4,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Text(
                                      uiCopy(context, 'Créer mon compte'),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 12),
                      Center(
                        child: TextButton(
                          onPressed: _busy ? null : () => context.go('/login'),
                          child: Text(
                            uiCopy(context, 'Déjà un compte ? Se connecter'),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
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

class _FormCard extends StatelessWidget {
  const _FormCard({
    required this.isDark,
    required this.children,
    this.padding = const EdgeInsets.fromLTRB(16, 18, 16, 18),
  });

  final bool isDark;
  final List<Widget> children;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(22);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: AppColors.textDark.withValues(alpha: 0.04),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ],
      ),
      child: Material(
        color: scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: scheme.outline),
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.number, required this.title});

  final String number;
  final String title;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            number,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w900,
              color: scheme.primary,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }
}

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_feedback.dart';
import '../../l10n/ui_copy.dart';
import '../../providers/auth_provider.dart';
import '../../services/auth_repository.dart';

/// Connexion par e-mail ou téléphone, afin de conserver l'accès aux comptes historiques.
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _identifier = TextEditingController();
  final _password = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    AuthRepository.instance.rememberedIdentifier().then((value) {
      if (mounted && value != null && _identifier.text.isEmpty) {
        _identifier.text = value;
      }
    });
  }

  @override
  void dispose() {
    _identifier.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    await ref
        .read(authControllerProvider.notifier)
        .login(phone: _identifier.text.trim(), password: _password.text);
    if (!mounted) return;
    final result = ref.read(authControllerProvider);
    if (!result.hasError && result.hasValue) {
      // The password is saved by the OS password manager, never by the app.
      TextInput.finishAutofillContext(shouldSave: true);
    }
  }

  bool get _emailNeedsVerification {
    final error = ref.read(authControllerProvider).error;
    if (error is! DioException) return false;
    final data = error.response?.data;
    return data is Map &&
        data['error'] is Map &&
        (data['error'] as Map)['code'] == 'EMAIL_NOT_VERIFIED';
  }

  Future<void> _resendVerification() async {
    final email = _identifier.text.trim();
    if (!email.contains('@') || _password.text.isEmpty) return;
    try {
      final challenge = await ref
          .read(authControllerProvider.notifier)
          .resendVerificationForAccount(email: email, password: _password.text);
      if (mounted) await context.push('/verify-email', extra: challenge);
    } catch (error) {
      if (mounted) {
        showErrorSnackBar(
          context,
          uiCopy(context, AuthController.messageFrom(error)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final state = ref.watch(authControllerProvider);
    final message = state.hasError
        ? AuthController.messageFrom(state.error!)
        : '';

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Form(
                key: _formKey,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // En-tête de marque dégradé
                      Container(
                        padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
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
                          borderRadius: BorderRadius.circular(26),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.deepGreen.withValues(alpha: 0.22),
                              blurRadius: 22,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 46,
                                  height: 46,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(15),
                                    border: Border.all(
                                      color: Colors.white.withValues(alpha: 0.35),
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.account_balance_wallet_rounded,
                                    color: Colors.white,
                                    size: 24,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.18),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: const Text(
                                    'MyBudget',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.2,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 18),
                            Text(
                              uiCopy(context, 'Bon retour !'),
                              style: theme.textTheme.headlineMedium?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -0.4,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              uiCopy(
                                context,
                                'Connecte-toi pour retrouver ton budget.',
                              ),
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 13.5,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 18),

                      // Carte de formulaire
                      Container(
                        padding: const EdgeInsets.fromLTRB(18, 22, 18, 20),
                        decoration: BoxDecoration(
                          color: scheme.surface,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: scheme.outline),
                          boxShadow: isDark
                              ? null
                              : [
                                  BoxShadow(
                                    color: AppColors.textDark.withValues(alpha: 0.05),
                                    blurRadius: 18,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextFormField(
                              controller: _identifier,
                              keyboardType: TextInputType.emailAddress,
                              autofillHints: const [
                                AutofillHints.username,
                                AutofillHints.email,
                              ],
                              textInputAction: TextInputAction.next,
                              autocorrect: false,
                              key: const ValueKey('auth_identifier_field'),
                              decoration: InputDecoration(
                                labelText: uiCopy(context, 'E-mail ou téléphone'),
                                prefixIcon: Icon(
                                  Icons.person_outline_rounded,
                                  color: scheme.primary,
                                ),
                              ),
                              validator: (value) => (value ?? '').trim().isEmpty
                                  ? uiCopy(
                                      context,
                                      'Saisis ton e-mail ou ton téléphone',
                                    )
                                  : null,
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _password,
                              obscureText: _obscure,
                              autofillHints: const [AutofillHints.password],
                              key: const ValueKey('auth_password_field'),
                              textInputAction: TextInputAction.done,
                              onFieldSubmitted: (_) =>
                                  state.isLoading ? null : _submit(),
                              decoration: InputDecoration(
                                labelText: uiCopy(context, 'Mot de passe'),
                                prefixIcon: Icon(
                                  Icons.lock_outline_rounded,
                                  color: scheme.primary,
                                ),
                                suffixIcon: IconButton(
                                  tooltip: _obscure
                                      ? uiCopy(context, 'Afficher le mot de passe')
                                      : uiCopy(context, 'Masquer le mot de passe'),
                                  onPressed: () =>
                                      setState(() => _obscure = !_obscure),
                                  icon: Icon(
                                    _obscure
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                  ),
                                ),
                              ),
                              validator: (value) => (value ?? '').isEmpty
                                  ? uiCopy(context, 'Saisis ton mot de passe')
                                  : null,
                            ),
                            const SizedBox(height: 4),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed: state.isLoading
                                    ? null
                                    : () => context.go('/forgot-password'),
                                child: Text(
                                  uiCopy(context, 'Mot de passe oublié ?'),
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),

                            if (message.isNotEmpty) ...[
                              const SizedBox(height: 6),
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
                                child: Column(
                                  children: [
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.error_outline_rounded,
                                          size: 18,
                                          color: scheme.error,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            uiCopy(context, message),
                                            style: TextStyle(
                                              color: scheme.error,
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (_emailNeedsVerification) ...[
                                      const SizedBox(height: 4),
                                      Align(
                                        alignment: Alignment.centerLeft,
                                        child: TextButton.icon(
                                          onPressed: state.isLoading
                                              ? null
                                              : _resendVerification,
                                          icon: const Icon(
                                            Icons.mark_email_read_outlined,
                                            size: 16,
                                          ),
                                          label: Text(
                                            uiCopy(
                                              context,
                                              'Renvoyer le code de vérification',
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],

                            const SizedBox(height: 14),

                            // CTA principal dégradé
                            Container(
                              height: 54,
                              decoration: BoxDecoration(
                                gradient: state.isLoading
                                    ? null
                                    : const LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [
                                          AppColors.deepGreenLight,
                                          AppColors.deepGreen,
                                        ],
                                      ),
                                color: state.isLoading
                                    ? scheme.primary.withValues(alpha: 0.5)
                                    : null,
                                borderRadius: BorderRadius.circular(16),
                                boxShadow: state.isLoading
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
                                  onTap: state.isLoading ? null : _submit,
                                  child: Center(
                                    child: state.isLoading
                                        ? const SizedBox(
                                            width: 22,
                                            height: 22,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2.4,
                                              color: Colors.white,
                                            ),
                                          )
                                        : Text(
                                            uiCopy(context, 'Se connecter'),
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
                          ],
                        ),
                      ),

                      const SizedBox(height: 16),

                      // Navigation vers l'inscription
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.surface,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: scheme.outline),
                        ),
                        child: Column(
                          children: [
                            Text(
                              uiCopy(context, 'Nouveau sur MyBudget ?'),
                              style: TextStyle(
                                fontSize: 12.5,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 4),
                            TextButton.icon(
                              onPressed: state.isLoading
                                  ? null
                                  : () => context.go('/register'),
                              icon: const Icon(
                                Icons.person_add_alt_1_rounded,
                                size: 18,
                              ),
                              label: Text(
                                uiCopy(context, 'Créer un compte'),
                                style: const TextStyle(fontWeight: FontWeight.w800),
                              ),
                            ),
                          ],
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

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../l10n/ui_copy.dart';
import '../../core/utils/password_policy.dart';
import '../../providers/auth_provider.dart';
import '../../services/auth_repository.dart';

/// Mot de passe oublié / réinitialisation.
/// Flux : demande d'un code par e-mail, puis saisie du code et du nouveau mot de passe.
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _emailController = TextEditingController();
  final _tokenController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmationController = TextEditingController();
  bool _loading = false;
  bool _obscure = true;
  int _step = 0; // 0 = demande, 1 = réinitialisation
  String? _error;

  @override
  void dispose() {
    _emailController.dispose();
    _tokenController.dispose();
    _passwordController.dispose();
    _confirmationController.dispose();
    super.dispose();
  }

  Future<void> _requestReset() async {
    final email = _emailController.text.trim();
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      setState(() => _error = 'Entre une adresse e-mail valide.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final token = await AuthRepository.instance.forgotPassword(email: email);
      if (!mounted) return;
      setState(() {
        _step = 1;
        _tokenController.text =
            token; // Uniquement fourni en développement local.
      });
    } catch (e) {
      setState(
        () => _error = 'Impossible de demander une réinitialisation. Réessaie.',
      );
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _reset() async {
    if (_tokenController.text.trim().isEmpty) {
      setState(() => _error = 'Code de réinitialisation requis');
      return;
    }
    final passwordError = passwordValidationError(_passwordController.text);
    if (passwordError != null) {
      setState(() => _error = passwordError);
      return;
    }
    if (_passwordController.text != _confirmationController.text) {
      setState(() => _error = 'Les mots de passe ne correspondent pas');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final session = await AuthRepository.instance.resetPassword(
        email: _emailController.text.trim(),
        token: _tokenController.text.trim(),
        newPassword: _passwordController.text,
      );
      if (!mounted) return;
      // Nouveau mot de passe validé : on demande au gestionnaire du système
      // d'enregistrer les identifiants mis à jour et on connecte directement.
      TextInput.finishAutofillContext(shouldSave: true);
      ref.read(authNoticeProvider.notifier).set(AuthNotice.login);
      ref.read(authControllerProvider.notifier).setSession(session);
      context.go('/home');
    } catch (e) {
      setState(() => _error = 'Lien de réinitialisation invalide ou expiré');
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(uiCopy(context, 'Mot de passe oublié'))),
      body: SafeArea(
        child: AutofillGroup(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 24),
                const Icon(
                  Icons.lock_reset_outlined,
                  size: 64,
                  color: AppColors.deepGreen,
                ),
                const SizedBox(height: 16),
                Text(
                  _step == 0
                      ? uiCopy(context, 'Récupère ton accès')
                      : uiCopy(context, 'Nouveau mot de passe'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _step == 0
                      ? uiCopy(
                          context,
                          'Entre ton e-mail pour recevoir un code de réinitialisation.',
                        )
                      : uiCopy(
                          context,
                          'Choisis un nouveau mot de passe robuste et confirme-le.',
                        ),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 32),
                if (_step == 0)
                  TextFormField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    decoration: InputDecoration(
                      hintText: uiCopy(context, 'E-mail'),
                      prefixIcon: Icon(Icons.email_outlined),
                    ),
                  )
                else ...[
                  TextFormField(
                    controller: _tokenController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(6),
                    ],
                    decoration: InputDecoration(
                      hintText: uiCopy(context, 'Code reçu par e-mail'),
                      prefixIcon: Icon(Icons.vpn_key_outlined),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: _loading ? null : _requestReset,
                      child: Text(uiCopy(context, 'Renvoyer le code')),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _passwordController,
                    obscureText: _obscure,
                    autofillHints: const [AutofillHints.newPassword],
                    decoration: InputDecoration(
                      hintText: uiCopy(context, 'Nouveau mot de passe'),
                      helperText: uiCopy(
                        context,
                        '10 caractères minimum, une majuscule, une minuscule et un chiffre (72 octets maximum).',
                      ),
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscure
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                        ),
                        onPressed: () => setState(() => _obscure = !_obscure),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _confirmationController,
                    obscureText: _obscure,
                    autofillHints: const [AutofillHints.newPassword],
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => _loading ? null : _reset(),
                    decoration: InputDecoration(
                      hintText: uiCopy(
                        context,
                        'Confirmer le nouveau mot de passe',
                      ),
                      prefixIcon: Icon(Icons.lock_reset_outlined),
                    ),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    uiCopy(context, _error!),
                    style: const TextStyle(color: AppColors.expenseRed),
                    textAlign: TextAlign.center,
                  ),
                ],
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _loading
                      ? null
                      : (_step == 0 ? _requestReset : _reset),
                  child: _loading
                      ? const SizedBox(
                          height: 22,
                          width: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          _step == 0
                              ? uiCopy(context, 'Envoyer le code')
                              : uiCopy(
                                  context,
                                  'Réinitialiser le mot de passe',
                                ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

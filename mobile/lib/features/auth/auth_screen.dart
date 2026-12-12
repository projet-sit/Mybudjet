import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:dio/dio.dart';

import '../../core/widgets/app_feedback.dart';
import '../../providers/auth_provider.dart';
import '../../l10n/ui_copy.dart';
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
    final scheme = Theme.of(context).colorScheme;
    final state = ref.watch(authControllerProvider);
    final message = state.hasError
        ? AuthController.messageFrom(state.error!)
        : '';
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Form(
                key: _formKey,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        uiCopy(context, 'Bon retour !'),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        uiCopy(
                          context,
                          'Connecte-toi pour retrouver ton budget.',
                        ),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: 30),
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
                          prefixIcon: Icon(Icons.person_outline),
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
                          prefixIcon: const Icon(Icons.lock_outline),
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
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: state.isLoading
                              ? null
                              : () => context.go('/forgot-password'),
                          child: Text(uiCopy(context, 'Mot de passe oublié ?')),
                        ),
                      ),
                      if (message.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          uiCopy(context, message),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: scheme.error),
                        ),
                        if (_emailNeedsVerification)
                          TextButton(
                            onPressed: state.isLoading
                                ? null
                                : _resendVerification,
                            child: Text(
                              uiCopy(
                                context,
                                'Renvoyer le code de vérification',
                              ),
                            ),
                          ),
                      ],
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 54,
                        child: FilledButton(
                          onPressed: state.isLoading ? null : _submit,
                          child: state.isLoading
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Text(uiCopy(context, 'Se connecter')),
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextButton(
                        onPressed: state.isLoading
                            ? null
                            : () => context.go('/register'),
                        child: Text(uiCopy(context, 'Créer un compte')),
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

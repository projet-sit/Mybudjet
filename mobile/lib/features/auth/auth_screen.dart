import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/app_feedback.dart';
import '../../l10n/ui_copy.dart';
import '../../providers/auth_provider.dart';
import '../../services/auth_repository.dart';

/// Écran de connexion (thème sombre bleu nuit fidèle à la maquette).
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  static const _bg = Color(0xFF071A29);
  static const _inputFill = Color(0xFF12283A);
  static const _inputBorder = Color(0xFF2C465A);
  static const _hintColor = Color(0xFF7D95A8);
  static const _mutedText = Color(0xFF9FB2C2);
  static const _brandBlue = Color(0xFF38BDF8);
  static const _ctaBlue = Color(0xFF0672AA);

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

  InputDecoration _inputDecoration({
    required String hint,
    Widget? suffixIcon,
  }) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: _inputBorder, width: 1.1),
    );
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: _hintColor, fontSize: 15),
      filled: true,
      fillColor: _inputFill,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: border,
      enabledBorder: border,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _brandBlue, width: 1.4),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFF87171), width: 1.2),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFF87171), width: 1.4),
      ),
      errorStyle: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 12),
      suffixIcon: suffixIcon,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(authControllerProvider);
    final message = state.hasError
        ? AuthController.messageFrom(state.error!)
        : '';

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: _bg,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Form(
                  key: _formKey,
                  child: AutofillGroup(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'MyBudget',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: _brandBlue,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          uiCopy(context, 'Connexion'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 32,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          uiCopy(context, 'Connecte-toi à ton compte'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: _mutedText,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 28),

                        // E-mail ou téléphone
                        Text(
                          uiCopy(context, 'E-mail ou téléphone'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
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
                          style: const TextStyle(color: Colors.white, fontSize: 15),
                          cursorColor: _brandBlue,
                          decoration: _inputDecoration(hint: 'exemple@gmail.com'),
                          validator: (value) => (value ?? '').trim().isEmpty
                              ? uiCopy(context, 'Saisis ton e-mail ou ton téléphone')
                              : null,
                        ),
                        const SizedBox(height: 18),

                        // Mot de passe
                        Text(
                          uiCopy(context, 'Mot de passe'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _password,
                          obscureText: _obscure,
                          autofillHints: const [AutofillHints.password],
                          key: const ValueKey('auth_password_field'),
                          textInputAction: TextInputAction.done,
                          onFieldSubmitted: (_) => state.isLoading ? null : _submit(),
                          style: const TextStyle(color: Colors.white, fontSize: 15),
                          cursorColor: _brandBlue,
                          decoration: _inputDecoration(
                            hint: uiCopy(context, 'Ton mot de passe'),
                            suffixIcon: IconButton(
                              tooltip: _obscure
                                  ? uiCopy(context, 'Afficher le mot de passe')
                                  : uiCopy(context, 'Masquer le mot de passe'),
                              onPressed: () => setState(() => _obscure = !_obscure),
                              icon: Icon(
                                _obscure
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                                color: _hintColor,
                                size: 20,
                              ),
                            ),
                          ),
                          validator: (value) => (value ?? '').isEmpty
                              ? uiCopy(context, 'Saisis ton mot de passe')
                              : null,
                        ),
                        const SizedBox(height: 8),

                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: state.isLoading
                                ? null
                                : () => context.go('/forgot-password'),
                            style: TextButton.styleFrom(
                              foregroundColor: _brandBlue,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 6,
                              ),
                            ),
                            child: Text(
                              uiCopy(context, 'Mot de passe oublié ?'),
                              style: const TextStyle(
                                color: _brandBlue,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),

                        if (message.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF3F1D24),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: const Color(0xFFF87171).withValues(alpha: 0.45),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  uiCopy(context, message),
                                  style: const TextStyle(
                                    color: Color(0xFFFCA5A5),
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (_emailNeedsVerification)
                                  TextButton(
                                    onPressed: state.isLoading
                                        ? null
                                        : _resendVerification,
                                    style: TextButton.styleFrom(
                                      padding: const EdgeInsets.only(top: 4),
                                      foregroundColor: _brandBlue,
                                    ),
                                    child: Text(
                                      uiCopy(
                                        context,
                                        'Renvoyer le code de vérification',
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],

                        const SizedBox(height: 18),

                        // Bouton principal
                        SizedBox(
                          height: 54,
                          child: ElevatedButton(
                            onPressed: state.isLoading ? null : _submit,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _ctaBlue,
                              disabledBackgroundColor: _ctaBlue.withValues(alpha: 0.55),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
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
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                          ),
                        ),

                        const SizedBox(height: 36),

                        // Lien bas vers création de compte
                        Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              '${uiCopy(context, 'Pas encore de compte ?')} ',
                              style: const TextStyle(
                                color: _mutedText,
                                fontSize: 14,
                              ),
                            ),
                            GestureDetector(
                              onTap: state.isLoading
                                  ? null
                                  : () => context.go('/register'),
                              child: Text(
                                uiCopy(context, 'Créer un compte'),
                                style: const TextStyle(
                                  color: _brandBlue,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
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

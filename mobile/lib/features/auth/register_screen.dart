import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/utils/password_policy.dart';
import '../../l10n/ui_copy.dart';
import '../../providers/auth_provider.dart';

/// Écran d'inscription (thème sombre bleu nuit fidèle à la maquette).
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key, this.initialEmail = ''});

  final String initialEmail;

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  static const _bg = Color(0xFF071A29);
  static const _inputFill = Color(0xFF12283A);
  static const _inputBorder = Color(0xFF2C465A);
  static const _hintColor = Color(0xFF7D95A8);
  static const _mutedText = Color(0xFF9FB2C2);
  static const _brandBlue = Color(0xFF38BDF8);
  static const _ctaBlue = Color(0xFF0672AA);

  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _accepted = false;
  bool _showPassword = false;
  bool _showConfirmation = false;
  bool _busy = false;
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
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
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
      errorMaxLines: 2,
      suffixIcon: suffixIcon,
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 7),
        child: Text(
          text,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: _bg,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Form(
                  key: _formKey,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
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
                        const SizedBox(height: 16),
                        Text(
                          uiCopy(context, 'Créer un compte'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 30,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.5,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          uiCopy(context, 'C’est rapide et simple'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: _mutedText,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 24),

                        // Nom complet
                        _label(uiCopy(context, 'Nom complet')),
                        TextFormField(
                          key: const ValueKey('auth_name_field'),
                          controller: _name,
                          textCapitalization: TextCapitalization.words,
                          autofillHints: const [AutofillHints.name],
                          textInputAction: TextInputAction.next,
                          style: const TextStyle(color: Colors.white, fontSize: 15),
                          cursorColor: _brandBlue,
                          decoration: _inputDecoration(
                            hint: uiCopy(context, 'Ton nom et prénom'),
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
                        const SizedBox(height: 16),

                        // E-mail ou téléphone
                        _label(uiCopy(context, 'E-mail ou téléphone')),
                        TextFormField(
                          key: const ValueKey('auth_email_field'),
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                          textInputAction: TextInputAction.next,
                          autocorrect: false,
                          style: const TextStyle(color: Colors.white, fontSize: 15),
                          cursorColor: _brandBlue,
                          decoration: _inputDecoration(hint: 'exemple@gmail.com'),
                          validator: (value) => _validateEmail(value, context),
                        ),
                        const SizedBox(height: 16),

                        // Mot de passe
                        _label(uiCopy(context, 'Mot de passe')),
                        TextFormField(
                          key: const ValueKey('auth_password_field'),
                          controller: _password,
                          obscureText: !_showPassword,
                          enableSuggestions: false,
                          autocorrect: false,
                          autofillHints: const [AutofillHints.newPassword],
                          textInputAction: TextInputAction.next,
                          style: const TextStyle(color: Colors.white, fontSize: 15),
                          cursorColor: _brandBlue,
                          decoration: _inputDecoration(
                            hint: uiCopy(context, 'Crée un mot de passe'),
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
                                color: _hintColor,
                                size: 20,
                              ),
                            ),
                          ),
                          validator: _validatePassword,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          uiCopy(
                            context,
                            '10 caractères minimum, une majuscule, une minuscule et un chiffre (72 octets maximum).',
                          ),
                          style: const TextStyle(
                            color: _mutedText,
                            fontSize: 11.5,
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Confirmer le mot de passe
                        _label(uiCopy(context, 'Confirmer le mot de passe')),
                        TextFormField(
                          key: const ValueKey('auth_confirmation_field'),
                          controller: _confirmation,
                          obscureText: !_showConfirmation,
                          enableSuggestions: false,
                          autocorrect: false,
                          autofillHints: const [AutofillHints.newPassword],
                          textInputAction: TextInputAction.done,
                          onFieldSubmitted: (_) => _busy ? null : _submit(),
                          style: const TextStyle(color: Colors.white, fontSize: 15),
                          cursorColor: _brandBlue,
                          decoration: _inputDecoration(
                            hint: uiCopy(context, 'Retape le mot de passe'),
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
                                color: _hintColor,
                                size: 20,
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
                        const SizedBox(height: 16),

                        // Checkbox conditions d'utilisation
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            SizedBox(
                              width: 24,
                              height: 24,
                              child: Checkbox(
                                key: const ValueKey('auth_terms_checkbox'),
                                value: _accepted,
                                activeColor: _ctaBlue,
                                checkColor: Colors.white,
                                side: BorderSide.none,
                                fillColor: WidgetStateProperty.resolveWith((states) {
                                  if (states.contains(WidgetState.selected)) {
                                    return _ctaBlue;
                                  }
                                  return Colors.white;
                                }),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(3),
                                ),
                                onChanged: _busy
                                    ? null
                                    : (value) => setState(() {
                                          _accepted = value ?? false;
                                          _error = null;
                                        }),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: GestureDetector(
                                onTap: () => context.push('/privacy-policy'),
                                child: Text(
                                  uiCopy(
                                    context,
                                    "J’accepte les conditions d’utilisation",
                                  ),
                                  style: const TextStyle(
                                    color: Color(0xFFD5E1EA),
                                    fontSize: 13.5,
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
                            child: Text(
                              _error!,
                              style: const TextStyle(
                                color: Color(0xFFFCA5A5),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],

                        const SizedBox(height: 22),

                        // Bouton principal
                        SizedBox(
                          height: 54,
                          child: ElevatedButton(
                            onPressed: _busy ? null : _submit,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _ctaBlue,
                              disabledBackgroundColor: _ctaBlue.withValues(alpha: 0.55),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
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
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                          ),
                        ),

                        const SizedBox(height: 30),

                        // Lien bas vers connexion
                        Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              '${uiCopy(context, 'Déjà un compte ?')} ',
                              style: const TextStyle(
                                color: _mutedText,
                                fontSize: 14,
                              ),
                            ),
                            GestureDetector(
                              onTap: _busy ? null : () => context.go('/login'),
                              child: Text(
                                uiCopy(context, 'Se connecter'),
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

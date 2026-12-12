import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../l10n/ui_copy.dart';
import '../../providers/auth_provider.dart';
import '../../services/auth_repository.dart';

class EmailVerificationScreen extends ConsumerStatefulWidget {
  const EmailVerificationScreen({super.key, required this.challenge});

  final RegistrationChallenge challenge;

  @override
  ConsumerState<EmailVerificationScreen> createState() =>
      _EmailVerificationScreenState();
}

class _EmailVerificationScreenState
    extends ConsumerState<EmailVerificationScreen> {
  final _code = TextEditingController();
  late RegistrationChallenge _challenge = widget.challenge;
  late DateTime _resendAt = DateTime.now().add(const Duration(seconds: 60));
  Timer? _ticker;
  bool _busy = false;
  String? _error;

  /// `_error` porte un message informatif (code renvoyé) et non une erreur.
  bool _errorIsInfo = false;
  int _secondsLeft = 60;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(
        () => _secondsLeft = _resendAt
            .difference(DateTime.now())
            .inSeconds
            .clamp(0, 60),
      );
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _code.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (_busy || !RegExp(r'^\d{6}$').hasMatch(_code.text)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    FocusScope.of(context).unfocus();
    try {
      final session = await ref
          .read(authControllerProvider.notifier)
          .verifyRegistrationCode(challengeId: _challenge.id, code: _code.text);
      if (!mounted) return;
      await ref
          .read(authControllerProvider.notifier)
          .completeRegistration(session);
      if (!mounted) return;
      // Offers the verified credentials to Android/iOS autofill for next login.
      TextInput.finishAutofillContext(shouldSave: true);
      context.go('/home');
    } catch (error) {
      if (!mounted) return;
      final message = AuthController.messageFrom(error);
      setState(() {
        _busy = false;
        _errorIsInfo = false;
        _error = message.isEmpty
            ? 'Code incorrect ou expiré. Vérifie le code reçu et réessaie.'
            : message;
      });
    }
  }

  Future<void> _resend() async {
    if (_busy || _secondsLeft > 0) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final next = await ref
          .read(authControllerProvider.notifier)
          .resendRegistrationCode(_challenge.id);
      if (!mounted) return;
      setState(() {
        _challenge = next;
        _resendAt = DateTime.now().add(const Duration(seconds: 60));
        _secondsLeft = 60;
        _code.clear();
        _error = 'Un nouveau code a été envoyé.';
        _errorIsInfo = true;
      });
    } catch (error) {
      if (!mounted) return;
      final message = AuthController.messageFrom(error);
      setState(() {
        _errorIsInfo = false;
        _error = message.isEmpty
            ? 'Envoi impossible. Réessaie dans un instant.'
            : message;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editEmail() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(authControllerProvider.notifier)
          .cancelRegistrationCode(_challenge.id);
      if (mounted) {
        context.go(
          '/register?email=${Uri.encodeQueryComponent(_challenge.email)}',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _errorIsInfo = false;
          _error =
              'Impossible de modifier maintenant. Vérifie ta connexion et réessaie.';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final expired = DateTime.now().isAfter(_challenge.expiresAt);
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: _busy ? null : _editEmail,
          icon: const Icon(Icons.arrow_back),
        ),
        title: Text(uiCopy(context, 'Vérification e-mail')),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 16),
                  Text(
                    uiCopy(context, 'Vérifiez votre adresse e-mail'),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    uiCopy(
                      context,
                      'Nous avons envoyé un code à 6 chiffres à ${_challenge.destination}.',
                      english:
                          'We sent a 6-digit code to ${_challenge.destination}.',
                    ),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      height: 1.45,
                    ),
                  ),
                  TextButton(
                    onPressed: _busy ? null : _editEmail,
                    child: Text(uiCopy(context, 'Modifier l’adresse e-mail')),
                  ),
                  const SizedBox(height: 18),
                  TextField(
                    key: const ValueKey('auth_otp_field'),
                    controller: _code,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.oneTimeCode],
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(6),
                    ],
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 27,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 10,
                    ),
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => _verify(),
                    decoration: InputDecoration(
                      labelText: uiCopy(context, 'Code de vérification'),
                      hintText: '000000',
                      counterText: '',
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      uiCopy(context, _error!),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _errorIsInfo ? scheme.primary : scheme.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  SizedBox(
                    height: 54,
                    child: FilledButton(
                      key: const ValueKey('verify_email_button'),
                      onPressed: _busy || _code.text.length != 6 || expired
                          ? null
                          : _verify,
                      child: _busy
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(
                              uiCopy(context, 'Vérifier mon adresse e-mail'),
                            ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: _busy || _secondsLeft > 0 ? null : _resend,
                    child: Text(
                      _secondsLeft > 0
                          ? uiCopy(
                              context,
                              'Renvoyer le code dans ${_secondsLeft}s',
                              english: 'Resend code in ${_secondsLeft}s',
                            )
                          : uiCopy(context, 'Renvoyer le code'),
                    ),
                  ),
                  Text(
                    uiCopy(
                      context,
                      'Le code est valable 10 minutes. Ne le partagez avec personne.',
                      english:
                          'The code is valid for 10 minutes. Do not share it with anyone.',
                    ),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

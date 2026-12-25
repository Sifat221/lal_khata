import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/credit_footer.dart';
import '../../../l10n/app_localizations.dart';
import '../data/auth_repository.dart';
import 'auth_providers.dart';

/// Maps Firebase Auth error codes to localized Bangla/English messages
/// (Section 12.1 error table).
String? localizeAuthError(AppLocalizations l10n, Object error) {
  if (error is AuthFailure) {
    return switch (error.code) {
      'cancelled' => null,
      'invalid-email' => l10n.authErrorInvalidEmail,
      'user-disabled' => l10n.authErrorUserDisabled,
      'user-not-found' => l10n.authErrorUserNotFound,
      'wrong-password' ||
      'invalid-credential' ||
      'INVALID_LOGIN_CREDENTIALS' => l10n.authErrorWrongPassword,
      'email-already-in-use' => l10n.authErrorEmailInUse,
      'weak-password' => l10n.authErrorWeakPassword,
      'too-many-requests' => l10n.authErrorTooManyRequests,
      'network-request-failed' => l10n.authErrorNetwork,
      'operation-not-allowed' => l10n.authErrorOperationNotAllowed,
      'account-exists-with-different-credential' =>
        l10n.authErrorDifferentCredential,
      'popup-blocked' => l10n.authErrorPopupBlocked,
      'popup-closed-by-user' || 'cancelled-popup-request' => null,
      _ => l10n.authErrorGeneric,
    };
  }
  return l10n.authErrorGeneric;
}

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isSignUp = false;
  String? _validationError;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submitEmail(AppLocalizations l10n) async {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (_isSignUp && name.isEmpty) {
      setState(() => _validationError = l10n.authErrorEnterName);
      return;
    }
    if (!email.contains('@') || !email.contains('.')) {
      setState(() => _validationError = l10n.authErrorInvalidEmail);
      return;
    }
    if (password.length < 6) {
      setState(() => _validationError = l10n.authErrorShortPassword);
      return;
    }
    setState(() => _validationError = null);

    final controller = ref.read(authControllerProvider.notifier);
    if (_isSignUp) {
      await controller.signUpWithEmail(
        name: name,
        email: email,
        password: password,
      );
    } else {
      await controller.signInWithEmail(email: email, password: password);
    }
  }

  Future<void> _showForgotPasswordDialog(AppLocalizations l10n) async {
    final sent = await showDialog<bool>(
      context: context,
      builder: (_) => _ForgotPasswordDialog(
        initialEmail: _emailController.text.trim(),
        onSend: (email) => ref
            .read(authControllerProvider.notifier)
            .sendPasswordResetEmail(email),
      ),
    );

    if (sent == true && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l10n.authResetSentMessage)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firebaseReady = ref.watch(firebaseReadyProvider);
    final authAction = ref.watch(authControllerProvider);
    final isLoading = authAction.isLoading;

    String? errorText = _validationError;
    if (errorText == null && authAction.hasError) {
      errorText = localizeAuthError(l10n, authAction.error!);
    }

    return Scaffold(
      backgroundColor: AppColors.maroon,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AppColors.maroonDark.withValues(alpha: 0.45),
                  border: Border.all(color: AppColors.gold, width: 1.4),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      l10n.appTitle,
                      textAlign: TextAlign.center,
                      style: AppTheme.ledgerText(
                        fontSize: 38,
                        color: AppColors.gold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.coverSubtitleEn,
                      textAlign: TextAlign.center,
                      style: AppTheme.uiText(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.goldLight,
                        letterSpacing: 3.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      l10n.coverTagline,
                      textAlign: TextAlign.center,
                      style: AppTheme.uiText(
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                        color: AppColors.goldLight,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: AppColors.paperWhite,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            _isSignUp
                                ? l10n.authSignUpTitle
                                : l10n.authSignInTitle,
                            style: AppTheme.ledgerText(
                              fontSize: 22,
                              color: AppColors.maroon,
                            ),
                          ),
                          const SizedBox(height: 14),
                          if (_isSignUp) ...[
                            TextField(
                              key: const ValueKey('auth_name_field'),
                              controller: _nameController,
                              maxLength: 120,
                              buildCounter:
                                  (
                                    _, {
                                    required currentLength,
                                    required isFocused,
                                    required maxLength,
                                  }) => null,
                              textInputAction: TextInputAction.next,
                              style: AppTheme.ledgerText(
                                fontSize: 17,
                                color: AppColors.ink,
                              ),
                              decoration: InputDecoration(
                                labelText: l10n.authNameLabel,
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                          TextField(
                            key: const ValueKey('auth_email_field'),
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            style: AppTheme.uiText(
                              fontSize: 16,
                              fontWeight: FontWeight.w400,
                              color: AppColors.ink,
                            ),
                            decoration: InputDecoration(
                              labelText: l10n.authEmailLabel,
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            key: const ValueKey('auth_password_field'),
                            controller: _passwordController,
                            obscureText: true,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _submitEmail(l10n),
                            style: AppTheme.uiText(
                              fontSize: 16,
                              fontWeight: FontWeight.w400,
                              color: AppColors.ink,
                            ),
                            decoration: InputDecoration(
                              labelText: l10n.authPasswordLabel,
                            ),
                          ),
                          if (!_isSignUp)
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                key: const ValueKey('auth_forgot_btn'),
                                onPressed: isLoading
                                    ? null
                                    : () => _showForgotPasswordDialog(l10n),
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(44, 44),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                ),
                                child: Text(
                                  l10n.authForgotPassword,
                                  style: AppTheme.uiText(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.ink,
                                  ),
                                ),
                              ),
                            ),
                          if (errorText != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              errorText,
                              key: const ValueKey('auth_error_text'),
                              style: AppTheme.uiText(
                                fontSize: 13,
                                color: AppColors.khoroch,
                              ),
                            ),
                          ],
                          const SizedBox(height: 14),
                          ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 48),
                            child: ElevatedButton(
                              key: const ValueKey('auth_submit_btn'),
                              onPressed: isLoading
                                  ? null
                                  : () => _submitEmail(l10n),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.maroon,
                                foregroundColor: AppColors.goldLight,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              child: isLoading
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: AppColors.gold,
                                      ),
                                    )
                                  : Text(
                                      _isSignUp
                                          ? l10n.authSignUpButton
                                          : l10n.authSignInButton,
                                      textAlign: TextAlign.center,
                                      style: AppTheme.uiText(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.goldLight,
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 48),
                            child: OutlinedButton.icon(
                              onPressed: isLoading
                                  ? null
                                  : () => ref
                                        .read(authControllerProvider.notifier)
                                        .signInWithGoogle(),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.ink,
                                side: const BorderSide(
                                  color: AppColors.ink,
                                  width: 1.2,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              icon: const Icon(Icons.account_circle_outlined),
                              label: Text(
                                l10n.authGoogleButton,
                                textAlign: TextAlign.center,
                                style: AppTheme.uiText(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.ink,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextButton(
                            key: const ValueKey('auth_toggle_mode_btn'),
                            onPressed: isLoading
                                ? null
                                : () {
                                    setState(() {
                                      _isSignUp = !_isSignUp;
                                      _validationError = null;
                                    });
                                  },
                            style: TextButton.styleFrom(
                              minimumSize: const Size(44, 44),
                            ),
                            child: Text(
                              _isSignUp
                                  ? l10n.authSwitchToSignIn
                                  : l10n.authSwitchToSignUp,
                              textAlign: TextAlign.center,
                              style: AppTheme.uiText(
                                fontSize: 13,
                                color: AppColors.muted,
                              ),
                            ),
                          ),
                          if (MediaQuery.viewInsetsOf(context).bottom == 0)
                            const Padding(
                              padding: EdgeInsets.only(top: 10),
                              child: CreditFooter(
                                key: ValueKey('auth_credit_footer'),
                                tone: CreditFooterTone.paper,
                                hideWhenKeyboardOpen: true,
                              ),
                            ),
                        ],
                      ),
                    ),
                    // Debug-only in-memory preview when Firebase is unconfigured.
                    if (kDebugMode && !firebaseReady) ...[
                      const SizedBox(height: 14),
                      Text(
                        l10n.authDemoNotice,
                        textAlign: TextAlign.center,
                        style: AppTheme.uiText(
                          fontSize: 12,
                          fontWeight: FontWeight.w400,
                          color: AppColors.goldLight,
                        ),
                      ),
                      const SizedBox(height: 10),
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: ElevatedButton(
                          key: const ValueKey('auth_demo_btn'),
                          onPressed: isLoading
                              ? null
                              : () => ref
                                    .read(authControllerProvider.notifier)
                                    .enterDemoMode(),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.gold,
                            foregroundColor: AppColors.maroonDark,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: Text(
                            l10n.authDemoButton,
                            textAlign: TextAlign.center,
                            style: AppTheme.uiText(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: AppColors.maroonDark,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ForgotPasswordDialog extends StatefulWidget {
  const _ForgotPasswordDialog({
    required this.initialEmail,
    required this.onSend,
  });

  final String initialEmail;
  final Future<void> Function(String email) onSend;

  @override
  State<_ForgotPasswordDialog> createState() => _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends State<_ForgotPasswordDialog> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      backgroundColor: AppColors.paperWhite,
      title: Text(
        l10n.authResetTitle,
        style: AppTheme.ledgerText(fontSize: 20, color: AppColors.maroon),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.authResetSubtitle,
            style: AppTheme.uiText(
              fontSize: 13.5,
              fontWeight: FontWeight.w400,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('reset_email_field'),
            controller: _controller,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(labelText: l10n.authEmailLabel),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: AppTheme.uiText(fontSize: 13, color: AppColors.khoroch),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.bakiCancelButton),
        ),
        ElevatedButton(
          key: const ValueKey('reset_send_btn'),
          onPressed: () async {
            final email = _controller.text.trim();
            if (!email.contains('@') || !email.contains('.')) {
              setState(() => _error = l10n.authErrorInvalidEmail);
              return;
            }
            try {
              await widget.onSend(email);
              if (context.mounted) Navigator.of(context).pop(true);
            } catch (e) {
              if (mounted) {
                setState(
                  () => _error =
                      localizeAuthError(l10n, e) ?? l10n.authErrorGeneric,
                );
              }
            }
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.maroon,
            foregroundColor: AppColors.goldLight,
          ),
          child: Text(l10n.authResetSendButton),
        ),
      ],
    );
  }
}

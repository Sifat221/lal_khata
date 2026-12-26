import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/platform_capabilities.dart';
import '../../../core/crypto/khata_crypto.dart';
import '../../../core/crypto/passphrase_validator.dart';
import '../../../core/crypto/recovery_code.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/bangla_formatters.dart';
import '../../../core/widgets/app_messenger.dart';
import '../../../core/widgets/khata_splash_screen.dart';
import '../../../core/widgets/maroon_header.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../security/app_lock.dart';
import '../data/backup_export.dart';
import '../data/v1_to_v2_migrator.dart';
import 'encryption_providers.dart';

String _localizeRejection(
  AppLocalizations l10n,
  PassphraseRejectionReason reason,
) {
  return switch (reason) {
    PassphraseRejectionReason.tooShort => l10n.e2eeErrTooShort,
    PassphraseRejectionReason.allDigits => l10n.e2eeErrAllDigits,
    PassphraseRejectionReason.tooRepetitive => l10n.e2eeErrRepetitive,
    PassphraseRejectionReason.commonPassword => l10n.e2eeErrCommon,
    PassphraseRejectionReason.containsPersonalInfo => l10n.e2eeErrPersonal,
  };
}

String _localizeStrength(AppLocalizations l10n, PassphraseStrength strength) {
  return switch (strength) {
    PassphraseStrength.weak => l10n.e2eeStrengthWeak,
    PassphraseStrength.fair => l10n.e2eeStrengthFair,
    PassphraseStrength.good => l10n.e2eeStrengthGood,
    PassphraseStrength.strong => l10n.e2eeStrengthStrong,
  };
}

Color _strengthColor(PassphraseStrength strength) {
  return switch (strength) {
    PassphraseStrength.weak => AppColors.khoroch,
    PassphraseStrength.fair => AppColors.marginRed,
    PassphraseStrength.good => AppColors.ink,
    PassphraseStrength.strong => AppColors.joma,
  };
}

/// Top-level gate widget displayed by [LalKhataApp] whenever E2EE is enabled
/// and the user's vault is loading, needs initial setup, or is locked.
class EncryptionVaultGate extends ConsumerStatefulWidget {
  const EncryptionVaultGate({super.key});

  @override
  ConsumerState<EncryptionVaultGate> createState() =>
      _EncryptionVaultGateState();
}

class _EncryptionVaultGateState extends ConsumerState<EncryptionVaultGate> {
  bool _showRecoveryUnlock = false;

  @override
  Widget build(BuildContext context) {
    final vault = ref.watch(encryptionVaultProvider);
    if (vault.requiresMigration) {
      return const MigrationScreen();
    }
    return switch (vault.status) {
      EncryptionVaultStatus.loading => const KhataSplashScreen(),
      EncryptionVaultStatus.needsSetup => const PassphraseSetupScreen(),
      EncryptionVaultStatus.locked =>
        _showRecoveryUnlock
            ? RecoveryUnlockScreen(
                onBack: () => setState(() => _showRecoveryUnlock = false),
              )
            : VaultUnlockScreen(
                onUseRecoveryCode: () =>
                    setState(() => _showRecoveryUnlock = true),
              ),
      EncryptionVaultStatus.unlocked ||
      EncryptionVaultStatus.demoBypass => const SizedBox.shrink(),
    };
  }
}

/// Screen 1 & 2: Setup passphrase (with strength meter, blocklist, optional
/// random suggestion, remember-on-device toggle) -> Recovery Code with
/// `FLAG_SECURE` and 2-group confirmation step.
class PassphraseSetupScreen extends ConsumerStatefulWidget {
  const PassphraseSetupScreen({
    super.key,
    this.onBackupBeforeMigrate,
  });

  /// Optional callback invoked during v1->v2 migration to export a plaintext
  /// JSON backup before encrypting.
  final Future<void> Function(BuildContext context)? onBackupBeforeMigrate;

  @override
  ConsumerState<PassphraseSetupScreen> createState() =>
      _PassphraseSetupScreenState();
}

class _PassphraseSetupScreenState extends ConsumerState<PassphraseSetupScreen> {
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _obscure = true;
  bool _rememberOnDevice = true;
  String? _errorText;
  String? _pendingRecoveryCode;
  String? _confirmedPassphrase;

  @override
  void initState() {
    super.initState();
    _rememberOnDevice =
        ref.read(platformCapabilitiesProvider).supportsSecureDekCaching;
  }

  @override
  void dispose() {
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  void _suggestRandom() {
    final suggested = PassphraseValidator.generateRandomPassphrase();
    setState(() {
      _passCtrl.text = suggested;
      _confirmCtrl.text = suggested;
      _obscure = false;
      _errorText = null;
    });
  }

  void _proceedToRecovery(AppLocalizations l10n) {
    final user = ref.read(currentUserProvider);
    final pass = _passCtrl.text;
    final assessment = PassphraseValidator.evaluate(
      pass,
      userEmail: user?.email,
      displayName: user?.displayName,
    );
    if (!assessment.isAcceptable) {
      setState(() {
        _errorText = _localizeRejection(l10n, assessment.rejection!);
      });
      return;
    }
    if (pass != _confirmCtrl.text) {
      setState(() => _errorText = l10n.e2eeErrMismatch);
      return;
    }
    setState(() {
      _errorText = null;
      _confirmedPassphrase = pass;
      _pendingRecoveryCode = RecoveryCode.generate();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_pendingRecoveryCode != null && _confirmedPassphrase != null) {
      return RecoveryCodeScreen(
        recoveryCode: _pendingRecoveryCode!,
        onBack: () => setState(() {
          _pendingRecoveryCode = null;
        }),
        onConfirmed: () => ref
            .read(encryptionVaultProvider.notifier)
            .completeSetup(
              passphrase: _confirmedPassphrase!,
              recoveryCode: _pendingRecoveryCode!,
              rememberOnDevice: _rememberOnDevice,
            ),
      );
    }

    final l10n = AppLocalizations.of(context);
    final caps = ref.watch(platformCapabilitiesProvider);
    final user = ref.watch(currentUserProvider);
    final assessment = PassphraseValidator.evaluate(
      _passCtrl.text,
      userEmail: user?.email,
      displayName: user?.displayName,
    );

    return Scaffold(
      key: const ValueKey('e2ee_setup_screen'),
      backgroundColor: AppColors.paper,
      body: Column(
        children: [
          MaroonHeader(
            title: l10n.e2eeSetupTitle,
            subtitle: l10n.e2eeSetupSubtitle,
          ),
          Expanded(
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _WarningCard(text: l10n.e2eeSetupWarning),
                    if (widget.onBackupBeforeMigrate != null) ...[
                      const SizedBox(height: 12),
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: OutlinedButton.icon(
                          key: const ValueKey('e2ee_backup_btn'),
                          onPressed: () =>
                              widget.onBackupBeforeMigrate!(context),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.ink,
                            side: const BorderSide(color: AppColors.ink),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          icon: const Icon(Icons.download_outlined, size: 19),
                          label: Text(l10n.e2eeMigrationBackupButton),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Material(
                      color: AppColors.paperWhite,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: const BorderSide(color: AppColors.border),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            key: const ValueKey('e2ee_setup_pass_field'),
                            controller: _passCtrl,
                            obscureText: _obscure,
                            onChanged: (_) => setState(() => _errorText = null),
                            style: AppTheme.uiText(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w400,
                              color: AppColors.ink,
                            ),
                            decoration: InputDecoration(
                              labelText: l10n.e2eePassphraseLabel,
                              suffixIcon: IconButton(
                                onPressed: () =>
                                    setState(() => _obscure = !_obscure),
                                icon: Icon(
                                  _obscure
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                  color: AppColors.muted,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          _StrengthMeter(
                            assessment: assessment,
                            label: _localizeStrength(l10n, assessment.strength),
                          ),
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              key: const ValueKey('e2ee_suggest_pass_btn'),
                              onPressed: _suggestRandom,
                              style: TextButton.styleFrom(
                                minimumSize: const Size(44, 44),
                                foregroundColor: AppColors.ink,
                              ),
                              icon: const Icon(Icons.casino_outlined, size: 18),
                              label: Text(l10n.e2eeSuggestPassphraseButton),
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            key: const ValueKey('e2ee_setup_confirm_field'),
                            controller: _confirmCtrl,
                            obscureText: _obscure,
                            onChanged: (_) => setState(() => _errorText = null),
                            style: AppTheme.uiText(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w400,
                              color: AppColors.ink,
                            ),
                            decoration: InputDecoration(
                              labelText: l10n.e2eePassphraseConfirmLabel,
                            ),
                          ),
                          if (caps.supportsSecureDekCaching) ...[
                            const SizedBox(height: 10),
                            SwitchListTile(
                              key: const ValueKey('e2ee_setup_remember_switch'),
                              contentPadding: EdgeInsets.zero,
                              activeThumbColor: AppColors.maroon,
                              title: Text(
                                l10n.e2eeRememberDeviceTitle,
                                style: AppTheme.uiText(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.ink,
                                ),
                              ),
                              subtitle: Text(
                                l10n.e2eeRememberDeviceHelper,
                                style: AppTheme.uiText(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w400,
                                  color: AppColors.muted,
                                ),
                              ),
                              value: _rememberOnDevice,
                              onChanged: (v) =>
                                  setState(() => _rememberOnDevice = v),
                            ),
                          ],
                          if (_errorText != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              _errorText!,
                              key: const ValueKey('e2ee_setup_error'),
                              style: AppTheme.uiText(
                                fontSize: 13,
                                color: AppColors.khoroch,
                              ),
                            ),
                          ],
                        ],
                      ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 50),
                      child: ElevatedButton(
                        key: const ValueKey('e2ee_setup_continue_btn'),
                        onPressed: () => _proceedToRecovery(l10n),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.maroon,
                          foregroundColor: AppColors.goldLight,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          l10n.e2eeContinueButton,
                          style: AppTheme.uiText(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.goldLight,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Screen 2: Recovery code display + mandatory 2-group confirmation step.
/// Change D: enables `FLAG_SECURE` on Android while visible and clears it on
/// exit unless App Lock is turned ON.
class RecoveryCodeScreen extends ConsumerStatefulWidget {
  const RecoveryCodeScreen({
    super.key,
    required this.recoveryCode,
    required this.onBack,
    required this.onConfirmed,
    this.confirmIndicesOverride,
  });

  final String recoveryCode;
  final VoidCallback onBack;
  final Future<void> Function() onConfirmed;
  final (int, int)? confirmIndicesOverride;

  @override
  ConsumerState<RecoveryCodeScreen> createState() => _RecoveryCodeScreenState();
}

class _RecoveryCodeScreenState extends ConsumerState<RecoveryCodeScreen> {
  late final List<String> _groups;
  late final int _idx1;
  late final int _idx2;
  final _group1Ctrl = TextEditingController();
  final _group2Ctrl = TextEditingController();
  bool _savedChecked = false;
  bool _submitting = false;
  String? _errorText;
  late final ScreenSecurityGateway _screenSecurity;
  late final bool _supportsScreenSecurity;
  bool _appLockEnabled = false;

  @override
  void initState() {
    super.initState();
    _groups = RecoveryCode.splitGroups(widget.recoveryCode);
    final pair =
        widget.confirmIndicesOverride ?? RecoveryCode.pickConfirmationIndices();
    _idx1 = pair.$1;
    _idx2 = pair.$2;

    _supportsScreenSecurity =
        ref.read(platformCapabilitiesProvider).supportsScreenSecurity;
    _screenSecurity = ref.read(screenSecurityGatewayProvider);
    _appLockEnabled = ref.read(appLockProvider).enabled;
    if (_supportsScreenSecurity) {
      unawaited(_screenSecurity.setSecureFlag(true));
    }
  }

  @override
  void dispose() {
    _group1Ctrl.dispose();
    _group2Ctrl.dispose();
    if (_supportsScreenSecurity && !_appLockEnabled) {
      unawaited(_screenSecurity.setSecureFlag(false));
    }
    super.dispose();
  }

  Future<void> _submit(AppLocalizations l10n) async {
    final g1 = RecoveryCode.normalize(_group1Ctrl.text);
    final g2 = RecoveryCode.normalize(_group2Ctrl.text);
    if (g1 != _groups[_idx1] || g2 != _groups[_idx2]) {
      setState(() => _errorText = l10n.e2eeRecoveryConfirmErr);
      return;
    }
    setState(() {
      _errorText = null;
      _submitting = true;
    });
    try {
      await widget.onConfirmed();
    } catch (_) {
      if (mounted) {
        setState(() {
          _errorText = l10n.genericError;
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    _appLockEnabled = ref.watch(appLockProvider.select((s) => s.enabled));
    final l10n = AppLocalizations.of(context);
    final isBangla = Localizations.localeOf(context).languageCode == 'bn';
    final label1 = l10n.e2eeRecoveryGroupLabel(
      BanglaFormatters.formatInt(_idx1 + 1, bangla: isBangla),
    );
    final label2 = l10n.e2eeRecoveryGroupLabel(
      BanglaFormatters.formatInt(_idx2 + 1, bangla: isBangla),
    );

    return Scaffold(
      key: const ValueKey('e2ee_recovery_screen'),
      backgroundColor: AppColors.paper,
      body: Column(
        children: [
          MaroonHeader(
            title: l10n.e2eeRecoveryTitle,
            subtitle: l10n.e2eeRecoverySubtitle,
            leading: SizedBox(
              width: 44,
              height: 44,
              child: IconButton(
                onPressed: _submitting ? null : widget.onBack,
                tooltip: l10n.backTooltip,
                icon: const Icon(
                  Icons.chevron_left,
                  color: AppColors.gold,
                  size: 28,
                ),
              ),
            ),
          ),
          Expanded(
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _WarningCard(text: l10n.e2eeRecoveryWarning),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.paperWhite,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.maroon, width: 1.3),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SelectableText(
                            widget.recoveryCode,
                            key: const ValueKey('e2ee_recovery_code_text'),
                            textAlign: TextAlign.center,
                            style: AppTheme.uiText(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                              letterSpacing: 1.1,
                            ),
                          ),
                          const SizedBox(height: 12),
                          ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 44),
                            child: OutlinedButton.icon(
                              key: const ValueKey('e2ee_recovery_copy_btn'),
                              onPressed: () async {
                                await Clipboard.setData(
                                  ClipboardData(text: widget.recoveryCode),
                                );
                                showAppSnackBar(l10n.e2eeRecoveryCopiedMessage);
                              },
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.ink,
                                side: const BorderSide(color: AppColors.border),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              icon: const Icon(Icons.copy_outlined, size: 18),
                              label: Text(l10n.e2eeRecoveryCopyButton),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Material(
                      color: AppColors.paperWhite,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: const BorderSide(color: AppColors.border),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            l10n.e2eeRecoveryConfirmPrompt,
                            style: AppTheme.uiText(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  key: const ValueKey('e2ee_recovery_g1_field'),
                                  controller: _group1Ctrl,
                                  textCapitalization:
                                      TextCapitalization.characters,
                                  onChanged: (_) =>
                                      setState(() => _errorText = null),
                                  decoration: InputDecoration(
                                    labelText: label1,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: TextField(
                                  key: const ValueKey('e2ee_recovery_g2_field'),
                                  controller: _group2Ctrl,
                                  textCapitalization:
                                      TextCapitalization.characters,
                                  onChanged: (_) =>
                                      setState(() => _errorText = null),
                                  decoration: InputDecoration(
                                    labelText: label2,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          CheckboxListTile(
                            key: const ValueKey('e2ee_recovery_saved_checkbox'),
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            activeColor: AppColors.maroon,
                            value: _savedChecked,
                            onChanged: (v) =>
                                setState(() => _savedChecked = v ?? false),
                            title: Text(
                              l10n.e2eeRecoverySavedCheckbox,
                              style: AppTheme.uiText(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                                color: AppColors.ink,
                              ),
                            ),
                          ),
                          if (_errorText != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              _errorText!,
                              key: const ValueKey('e2ee_recovery_error'),
                              style: AppTheme.uiText(
                                fontSize: 13,
                                color: AppColors.khoroch,
                              ),
                            ),
                          ],
                        ],
                      ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 50),
                      child: ElevatedButton(
                        key: const ValueKey('e2ee_recovery_finish_btn'),
                        onPressed: (!_savedChecked || _submitting)
                            ? null
                            : () => _submit(l10n),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.maroon,
                          foregroundColor: AppColors.goldLight,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: _submitting
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.gold,
                                ),
                              )
                            : Text(
                                l10n.e2eeRecoveryFinishButton,
                                style: AppTheme.uiText(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.goldLight,
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Screen 3: Unlock khata on a new device or browser session.
class VaultUnlockScreen extends ConsumerStatefulWidget {
  const VaultUnlockScreen({
    super.key,
    required this.onUseRecoveryCode,
  });

  final VoidCallback onUseRecoveryCode;

  @override
  ConsumerState<VaultUnlockScreen> createState() => _VaultUnlockScreenState();
}

class _VaultUnlockScreenState extends ConsumerState<VaultUnlockScreen> {
  final _passCtrl = TextEditingController();
  bool _obscure = true;
  bool _rememberOnDevice = true;
  bool _unlocking = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _rememberOnDevice =
        ref.read(platformCapabilitiesProvider).supportsSecureDekCaching &&
        ref.read(encryptionVaultProvider).rememberOnDevice;
  }

  @override
  void dispose() {
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _unlock(AppLocalizations l10n) async {
    final pass = _passCtrl.text;
    if (pass.isEmpty) {
      setState(() => _errorText = l10n.e2eeErrWrongPassphrase);
      return;
    }
    setState(() {
      _unlocking = true;
      _errorText = null;
    });
    try {
      await ref
          .read(encryptionVaultProvider.notifier)
          .unlockWithPassphrase(
            passphrase: pass,
            rememberOnDevice: _rememberOnDevice,
          );
    } on WeakKdfParametersException {
      if (mounted) {
        setState(() {
          _errorText = l10n.e2eeErrWeakStoredKdf;
          _unlocking = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _errorText = l10n.e2eeErrWrongPassphrase;
          _unlocking = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final caps = ref.watch(platformCapabilitiesProvider);

    return Scaffold(
      key: const ValueKey('e2ee_unlock_screen'),
      backgroundColor: AppColors.paper,
      body: Column(
        children: [
          MaroonHeader(
            title: l10n.e2eeUnlockTitle,
            subtitle: l10n.e2eeUnlockSubtitle,
          ),
          Expanded(
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 20, 18, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Material(
                      color: AppColors.paperWhite,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: const BorderSide(color: AppColors.border),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            key: const ValueKey('e2ee_unlock_pass_field'),
                            controller: _passCtrl,
                            obscureText: _obscure,
                            onSubmitted: (_) => _unlock(l10n),
                            onChanged: (_) => setState(() => _errorText = null),
                            decoration: InputDecoration(
                              labelText: l10n.e2eePassphraseLabel,
                              suffixIcon: IconButton(
                                onPressed: () =>
                                    setState(() => _obscure = !_obscure),
                                icon: Icon(
                                  _obscure
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                  color: AppColors.muted,
                                ),
                              ),
                            ),
                          ),
                          if (caps.supportsSecureDekCaching) ...[
                            const SizedBox(height: 10),
                            SwitchListTile(
                              key: const ValueKey('e2ee_unlock_remember_switch'),
                              contentPadding: EdgeInsets.zero,
                              activeThumbColor: AppColors.maroon,
                              title: Text(
                                l10n.e2eeRememberDeviceTitle,
                                style: AppTheme.uiText(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.ink,
                                ),
                              ),
                              subtitle: Text(
                                l10n.e2eeRememberDeviceHelper,
                                style: AppTheme.uiText(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w400,
                                  color: AppColors.muted,
                                ),
                              ),
                              value: _rememberOnDevice,
                              onChanged: (v) =>
                                  setState(() => _rememberOnDevice = v),
                            ),
                          ],
                          if (_errorText != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              _errorText!,
                              key: const ValueKey('e2ee_unlock_error'),
                              style: AppTheme.uiText(
                                fontSize: 13,
                                color: AppColors.khoroch,
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 50),
                            child: ElevatedButton(
                              key: const ValueKey('e2ee_unlock_btn'),
                              onPressed:
                                  _unlocking ? null : () => _unlock(l10n),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.maroon,
                                foregroundColor: AppColors.goldLight,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: _unlocking
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: AppColors.gold,
                                      ),
                                    )
                                  : Text(
                                      l10n.e2eeUnlockButton,
                                      style: AppTheme.uiText(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.goldLight,
                                      ),
                                    ),
                            ),
                          ),
                        ],
                      ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      key: const ValueKey('e2ee_unlock_use_recovery_btn'),
                      onPressed: _unlocking ? null : widget.onUseRecoveryCode,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(44, 44),
                      ),
                      child: Text(
                        l10n.e2eeUnlockUseRecoveryLink,
                        textAlign: TextAlign.center,
                        style: AppTheme.uiText(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                    TextButton(
                      key: const ValueKey('e2ee_unlock_reset_btn'),
                      onPressed: _unlocking
                          ? null
                          : () => showResetEncryptedDataFlow(context, ref),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(44, 44),
                      ),
                      child: Text(
                        l10n.e2eeUnlockResetLink,
                        textAlign: TextAlign.center,
                        style: AppTheme.uiText(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.khoroch,
                        ),
                      ),
                    ),
                    TextButton(
                      key: const ValueKey('e2ee_unlock_sign_out_btn'),
                      onPressed: _unlocking
                          ? null
                          : () async {
                              await ref
                                  .read(encryptionVaultProvider.notifier)
                                  .onSignOut();
                              await ref
                                  .read(authControllerProvider.notifier)
                                  .signOut();
                            },
                      style: TextButton.styleFrom(
                        minimumSize: const Size(44, 44),
                      ),
                      child: Text(
                        l10n.coverSignOutButton,
                        style: AppTheme.uiText(
                          fontSize: 13.5,
                          color: AppColors.muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Screen 4: Unlock by 128-bit recovery code and immediately set a new passphrase.
class RecoveryUnlockScreen extends ConsumerStatefulWidget {
  const RecoveryUnlockScreen({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  ConsumerState<RecoveryUnlockScreen> createState() =>
      _RecoveryUnlockScreenState();
}

class _RecoveryUnlockScreenState extends ConsumerState<RecoveryUnlockScreen> {
  final _codeCtrl = TextEditingController();
  final _newPassCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _obscure = true;
  bool _submitting = false;
  String? _errorText;

  @override
  void dispose() {
    _codeCtrl.dispose();
    _newPassCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit(AppLocalizations l10n) async {
    final code = _codeCtrl.text.trim();
    if (!RecoveryCode.isValidFormat(code)) {
      setState(() => _errorText = l10n.e2eeErrWrongRecovery);
      return;
    }
    final user = ref.read(currentUserProvider);
    final newPass = _newPassCtrl.text;
    final eval = PassphraseValidator.evaluate(
      newPass,
      userEmail: user?.email,
      displayName: user?.displayName,
    );
    if (!eval.isAcceptable) {
      setState(() => _errorText = _localizeRejection(l10n, eval.rejection!));
      return;
    }
    if (newPass != _confirmCtrl.text) {
      setState(() => _errorText = l10n.e2eeErrMismatch);
      return;
    }

    setState(() {
      _submitting = true;
      _errorText = null;
    });
    try {
      final remember =
          ref.read(platformCapabilitiesProvider).supportsSecureDekCaching;
      await ref
          .read(encryptionVaultProvider.notifier)
          .unlockWithRecoveryCodeAndSetNewPassphrase(
            recoveryCode: code,
            newPassphrase: newPass,
            rememberOnDevice: remember,
          );
    } on WeakKdfParametersException {
      if (mounted) {
        setState(() {
          _errorText = l10n.e2eeErrWeakStoredKdf;
          _submitting = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _errorText = l10n.e2eeErrWrongRecovery;
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final user = ref.watch(currentUserProvider);
    final eval = PassphraseValidator.evaluate(
      _newPassCtrl.text,
      userEmail: user?.email,
      displayName: user?.displayName,
    );

    return Scaffold(
      key: const ValueKey('e2ee_recovery_unlock_screen'),
      backgroundColor: AppColors.paper,
      body: Column(
        children: [
          MaroonHeader(
            title: l10n.e2eeRecoveryUnlockTitle,
            subtitle: l10n.e2eeRecoveryUnlockSubtitle,
            leading: SizedBox(
              width: 44,
              height: 44,
              child: IconButton(
                onPressed: _submitting ? null : widget.onBack,
                tooltip: l10n.backTooltip,
                icon: const Icon(
                  Icons.chevron_left,
                  color: AppColors.gold,
                  size: 28,
                ),
              ),
            ),
          ),
          Expanded(
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.paperWhite,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            key: const ValueKey('e2ee_rec_unlock_code_field'),
                            controller: _codeCtrl,
                            textCapitalization: TextCapitalization.characters,
                            onChanged: (_) => setState(() => _errorText = null),
                            decoration: InputDecoration(
                              labelText: l10n.e2eeRecoveryCodeLabel,
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            key: const ValueKey('e2ee_rec_unlock_pass_field'),
                            controller: _newPassCtrl,
                            obscureText: _obscure,
                            onChanged: (_) => setState(() => _errorText = null),
                            decoration: InputDecoration(
                              labelText: l10n.e2eeNewPassphraseLabel,
                              suffixIcon: IconButton(
                                onPressed: () =>
                                    setState(() => _obscure = !_obscure),
                                icon: Icon(
                                  _obscure
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                  color: AppColors.muted,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          _StrengthMeter(
                            assessment: eval,
                            label: _localizeStrength(l10n, eval.strength),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            key: const ValueKey(
                              'e2ee_rec_unlock_confirm_field',
                            ),
                            controller: _confirmCtrl,
                            obscureText: _obscure,
                            onChanged: (_) => setState(() => _errorText = null),
                            decoration: InputDecoration(
                              labelText: l10n.e2eePassphraseConfirmLabel,
                            ),
                          ),
                          if (_errorText != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              _errorText!,
                              key: const ValueKey('e2ee_rec_unlock_error'),
                              style: AppTheme.uiText(
                                fontSize: 13,
                                color: AppColors.khoroch,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 50),
                      child: ElevatedButton(
                        key: const ValueKey('e2ee_rec_unlock_submit_btn'),
                        onPressed: _submitting ? null : () => _submit(l10n),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.maroon,
                          foregroundColor: AppColors.goldLight,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: _submitting
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.gold,
                                ),
                              )
                            : Text(
                                l10n.e2eeRecoveryUnlockButton,
                                textAlign: TextAlign.center,
                                style: AppTheme.uiText(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.goldLight,
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Screen 5: Change Passphrase bottom sheet (re-wraps ONLY the 32-byte DEK).
Future<void> showChangePassphraseSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.paper,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => const ChangePassphraseSheet(),
  );
}

class ChangePassphraseSheet extends ConsumerStatefulWidget {
  const ChangePassphraseSheet({super.key});

  @override
  ConsumerState<ChangePassphraseSheet> createState() =>
      _ChangePassphraseSheetState();
}

class _ChangePassphraseSheetState extends ConsumerState<ChangePassphraseSheet> {
  final _currentCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _obscure = true;
  bool _saving = false;
  String? _errorText;

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _save(AppLocalizations l10n) async {
    final user = ref.read(currentUserProvider);
    final eval = PassphraseValidator.evaluate(
      _newCtrl.text,
      userEmail: user?.email,
      displayName: user?.displayName,
    );
    if (!eval.isAcceptable) {
      setState(() => _errorText = _localizeRejection(l10n, eval.rejection!));
      return;
    }
    if (_newCtrl.text != _confirmCtrl.text) {
      setState(() => _errorText = l10n.e2eeErrMismatch);
      return;
    }
    setState(() {
      _saving = true;
      _errorText = null;
    });
    try {
      await ref
          .read(encryptionVaultProvider.notifier)
          .changePassphrase(
            currentPassphrase: _currentCtrl.text,
            newPassphrase: _newCtrl.text,
          );
      if (mounted) {
        Navigator.of(context).pop();
        showAppSnackBar(l10n.e2eeChangePassphraseSaved);
      }
    } on WeakKdfParametersException {
      if (mounted) {
        setState(() {
          _errorText = l10n.e2eeErrWeakStoredKdf;
          _saving = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _errorText = l10n.e2eeErrWrongPassphrase;
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final user = ref.watch(currentUserProvider);
    final eval = PassphraseValidator.evaluate(
      _newCtrl.text,
      userEmail: user?.email,
      displayName: user?.displayName,
    );

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          12,
          20,
          MediaQuery.of(context).viewInsets.bottom + 22,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                l10n.e2eeChangePassphraseTitle,
                style: AppTheme.ledgerText(
                  fontSize: 22,
                  color: AppColors.maroon,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                l10n.e2eeChangePassphraseSubtitle,
                style: AppTheme.uiText(
                  fontSize: 13,
                  fontWeight: FontWeight.w400,
                  color: AppColors.muted,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                key: const ValueKey('e2ee_change_current_field'),
                controller: _currentCtrl,
                obscureText: _obscure,
                decoration: InputDecoration(
                  labelText: l10n.e2eeCurrentPassphraseLabel,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('e2ee_change_new_field'),
                controller: _newCtrl,
                obscureText: _obscure,
                onChanged: (_) => setState(() => _errorText = null),
                decoration: InputDecoration(
                  labelText: l10n.e2eeNewPassphraseLabel,
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => _obscure = !_obscure),
                    icon: Icon(
                      _obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      color: AppColors.muted,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              _StrengthMeter(
                assessment: eval,
                label: _localizeStrength(l10n, eval.strength),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey('e2ee_change_confirm_field'),
                controller: _confirmCtrl,
                obscureText: _obscure,
                onChanged: (_) => setState(() => _errorText = null),
                decoration: InputDecoration(
                  labelText: l10n.e2eePassphraseConfirmLabel,
                ),
              ),
              if (_errorText != null) ...[
                const SizedBox(height: 8),
                Text(
                  _errorText!,
                  key: const ValueKey('e2ee_change_error'),
                  style: AppTheme.uiText(
                    fontSize: 13,
                    color: AppColors.khoroch,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: ElevatedButton(
                  key: const ValueKey('e2ee_change_save_btn'),
                  onPressed: _saving ? null : () => _save(l10n),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.maroon,
                    foregroundColor: AppColors.goldLight,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.gold,
                          ),
                        )
                      : Text(
                          l10n.writeSaveChangesButton,
                          style: AppTheme.uiText(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.goldLight,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Screen 6: Double-confirmation reset flow that wipes all encrypted data so a
/// locked-out user who lost BOTH passphrase and recovery code can start fresh.
Future<bool> showResetEncryptedDataFlow(
  BuildContext context,
  WidgetRef ref,
) async {
  final l10n = AppLocalizations.of(context);

  // Confirmation 1
  final step1 = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: AppColors.paperWhite,
      title: Text(
        l10n.e2eeResetTitle1,
        style: AppTheme.ledgerText(fontSize: 20, color: AppColors.khoroch),
      ),
      content: Text(
        l10n.e2eeResetBody1,
        style: AppTheme.uiText(
          fontSize: 14,
          fontWeight: FontWeight.w400,
          color: AppColors.ink,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(l10n.bakiCancelButton),
        ),
        ElevatedButton(
          key: const ValueKey('e2ee_reset_step1_btn'),
          onPressed: () => Navigator.of(ctx).pop(true),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.khoroch,
            foregroundColor: AppColors.paperWhite,
          ),
          child: Text(l10n.e2eeResetContinueButton),
        ),
      ],
    ),
  );
  if (step1 != true || !context.mounted) return false;

  // Confirmation 2 (keyword entry)
  final step2 = await showDialog<bool>(
    context: context,
    builder: (_) => _ResetKeywordConfirmDialog(keyword: l10n.e2eeResetKeyword),
  );
  if (step2 != true || !context.mounted) return false;

  await ref.read(encryptionVaultProvider.notifier).resetEncryptedData();
  showAppSnackBar(l10n.e2eeResetDoneMessage);
  return true;
}

class _ResetKeywordConfirmDialog extends StatefulWidget {
  const _ResetKeywordConfirmDialog({required this.keyword});
  final String keyword;

  @override
  State<_ResetKeywordConfirmDialog> createState() =>
      _ResetKeywordConfirmDialogState();
}

class _ResetKeywordConfirmDialogState
    extends State<_ResetKeywordConfirmDialog> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final matches = _ctrl.text.trim() == widget.keyword;
    return AlertDialog(
      backgroundColor: AppColors.paperWhite,
      title: Text(
        l10n.e2eeResetTitle2,
        style: AppTheme.ledgerText(fontSize: 20, color: AppColors.khoroch),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.e2eeResetBody2(widget.keyword),
            style: AppTheme.uiText(
              fontSize: 14,
              fontWeight: FontWeight.w400,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const ValueKey('e2ee_reset_keyword_field'),
            controller: _ctrl,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(hintText: widget.keyword),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.bakiCancelButton),
        ),
        ElevatedButton(
          key: const ValueKey('e2ee_reset_step2_btn'),
          onPressed: matches ? () => Navigator.of(context).pop(true) : null,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.khoroch,
            foregroundColor: AppColors.paperWhite,
          ),
          child: Text(l10n.e2eeResetConfirmButton),
        ),
      ],
    );
  }
}

class _WarningCard extends StatelessWidget {
  const _WarningCard({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.paperCard,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.marginRed, width: 1.1),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(
              Icons.warning_amber_rounded,
              color: AppColors.khoroch,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: AppTheme.uiText(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: AppColors.khoroch,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StrengthMeter extends StatelessWidget {
  const _StrengthMeter({required this.assessment, required this.label});

  final PassphraseAssessment assessment;
  final String label;

  @override
  Widget build(BuildContext context) {
    final color = _strengthColor(assessment.strength);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: assessment.score,
            minHeight: 6,
            backgroundColor: AppColors.paperDark,
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          key: const ValueKey('e2ee_strength_label'),
          style: AppTheme.uiText(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }
}

/// Screen shown to existing v1 accounts after passphrase setup/unlock so they
/// can export an optional plaintext JSON backup and run the crash-safe v1->v2
/// encryption migration before opening their ledger.
class MigrationScreen extends ConsumerStatefulWidget {
  const MigrationScreen({super.key});

  @override
  ConsumerState<MigrationScreen> createState() => _MigrationScreenState();
}

class _MigrationScreenState extends ConsumerState<MigrationScreen> {
  bool _running = false;
  bool _exporting = false;
  bool _backupTaken = false;
  MigrationProgress? _progress;
  String? _error;

  V1ToV2Migrator? _buildMigrator() {
    final vault = ref.read(encryptionVaultProvider);
    final dek = vault.dek;
    if (dek == null) return null;
    final fs =
        ref.read(firestoreInstanceProvider) ?? FirebaseFirestore.instance;
    return V1ToV2Migrator(
      firestore: fs,
      crypto: ref.read(khataCryptoServiceProvider),
      dek: dek,
      clock: ref.read(clockProvider),
    );
  }

  Future<void> _exportBackup() async {
    final vault = ref.read(encryptionVaultProvider);
    final uid = vault.uid ?? ref.read(currentUserProvider)?.uid;
    final migrator = _buildMigrator();
    if (uid == null || migrator == null || _exporting) return;

    setState(() {
      _exporting = true;
      _error = null;
    });
    try {
      final jsonText = await migrator.exportPlaintextBackupJson(uid);
      final today = ref.read(todayDateKeyProvider);
      await ref
          .read(backupExporterProvider)
          .exportJson(
            fileName: 'lal_khata_backup_$today.json',
            jsonContent: jsonText,
          );
      if (!mounted) return;
      setState(() {
        _exporting = false;
        _backupTaken = true;
      });
      showAppSnackBar(AppLocalizations.of(context).e2eeMigrationBackupSuccess);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _exporting = false;
        _error = AppLocalizations.of(context).genericError;
      });
    }
  }

  Future<void> _startMigration() async {
    final vault = ref.read(encryptionVaultProvider);
    final uid = vault.uid ?? ref.read(currentUserProvider)?.uid;
    final envelope = vault.envelope;
    final migrator = _buildMigrator();
    if (uid == null || envelope == null || migrator == null || _running) return;

    setState(() {
      _running = true;
      _error = null;
    });
    try {
      await migrator.migrate(
        uid: uid,
        envelope: envelope,
        onProgress: (p) {
          if (mounted) {
            setState(() => _progress = p);
          }
        },
      );
      if (!mounted) return;
      final doneMsg = AppLocalizations.of(context).e2eeMigrationDoneMessage;
      ref.read(encryptionVaultProvider.notifier).markMigrationComplete();
      showAppSnackBar(doneMsg);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _running = false;
        _error = AppLocalizations.of(context).genericError;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isBn = Localizations.localeOf(context).languageCode == 'bn';
    final doneStr = _progress == null
        ? ''
        : BanglaFormatters.formatInt(_progress!.done, bangla: isBn);
    final totalStr = _progress == null
        ? ''
        : BanglaFormatters.formatInt(_progress!.total, bangla: isBn);

    return Scaffold(
      backgroundColor: AppColors.paper,
      body: Column(
        children: [
          MaroonHeader(
            title: l10n.e2eeMigrationTitle,
            subtitle: l10n.e2eeMigrationSubtitle,
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Material(
                    color: AppColors.paperWhite,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: const BorderSide(color: AppColors.border),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          OutlinedButton.icon(
                            key: const ValueKey('e2ee_migration_backup_btn'),
                            onPressed: (_running || _exporting)
                                ? null
                                : _exportBackup,
                            icon: Icon(
                              _backupTaken
                                  ? Icons.check_circle_outline
                                  : Icons.download_outlined,
                              size: 20,
                            ),
                            label: Text(l10n.e2eeMigrationBackupButton),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(48),
                              foregroundColor: AppColors.ink,
                              side: const BorderSide(color: AppColors.ink),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            l10n.e2eeMigrationBackupHint,
                            style: AppTheme.uiText(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w400,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (_running && _progress != null) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: _progress!.total > 0
                            ? (_progress!.done / _progress!.total).clamp(
                                0.0,
                                1.0,
                              )
                            : null,
                        minHeight: 8,
                        backgroundColor: AppColors.paperDark,
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          AppColors.joma,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n.e2eeMigrationProgress(doneStr, totalStr),
                      key: const ValueKey('e2ee_migration_progress_text'),
                      textAlign: TextAlign.center,
                      style: AppTheme.uiText(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (_error != null) ...[
                    Text(
                      _error!,
                      style: AppTheme.uiText(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.khoroch,
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  ElevatedButton(
                    key: const ValueKey('e2ee_migration_start_btn'),
                    onPressed: _running ? null : _startMigration,
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                      backgroundColor: AppColors.maroon,
                      foregroundColor: AppColors.goldLight,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: _running
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.goldLight,
                            ),
                          )
                        : Text(
                            l10n.e2eeMigrationStartButton,
                            style: AppTheme.uiText(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: AppColors.goldLight,
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

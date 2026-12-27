import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/platform_capabilities.dart';
import '../../../core/data/demo_seed_data.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/bangla_formatters.dart';
import '../../../core/utils/date_key.dart';
import '../../../core/widgets/app_messenger.dart';
import '../../../core/widgets/credit_footer.dart';
import '../../../core/widgets/segmented_toggle.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/domain/app_user.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../baki/presentation/baki_providers.dart';
import '../../bazar_list/presentation/bazar_list_providers.dart';
import '../../encryption/presentation/backup_restore_sheets.dart';
import '../../encryption/presentation/encryption_providers.dart';
import '../../encryption/presentation/encryption_screens.dart';
import '../../ledger/domain/ledger_calculator.dart';
import '../../ledger/domain/ledger_models.dart';
import '../../ledger/presentation/date_jump_search_sheet.dart';
import '../../ledger/presentation/ledger_providers.dart';
import '../../ledger/presentation/opening_balances_sheet.dart';
import '../../milan/presentation/milan_providers.dart';
import '../../reminders/daily_reminder.dart';
import '../../security/app_lock.dart';

class CoverScreen extends ConsumerStatefulWidget {
  const CoverScreen({super.key});

  @override
  ConsumerState<CoverScreen> createState() => _CoverScreenState();
}

class _CoverScreenState extends ConsumerState<CoverScreen> {
  final ScrollController _shelfController = ScrollController();
  int _lastShelfCount = 0;

  @override
  void dispose() {
    _shelfController.dispose();
    super.dispose();
  }

  void _scrollShelfToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_shelfController.hasClients) return;
      final maxExtent = _shelfController.position.maxScrollExtent;
      if (maxExtent > 0) {
        _shelfController.jumpTo(maxExtent);
      }
    });
  }

  Future<void> _showAccountSheet(
    BuildContext context, {
    required String displayName,
    required String email,
  }) async {
    // Refresh device screen-lock support asynchronously while opening immediately.
    if (ref.read(platformCapabilitiesProvider).supportsAppLock) {
      unawaited(ref.read(appLockProvider.notifier).refreshSupport());
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _KhataSettingsSheet(
        displayName: displayName,
        email: email,
      ),
    );
  }

  Future<void> _confirmLoadDemoData(BuildContext context, WidgetRef ref) async {
    if (!kDebugMode) return;
    final l10n = AppLocalizations.of(context);
    final user = ref.read(currentUserProvider);
    if (user == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        backgroundColor: AppColors.paperWhite,
        title: Text(
          l10n.coverLoadDemoTitle,
          style: AppTheme.ledgerText(fontSize: 20, color: AppColors.maroon),
        ),
        content: Text(
          l10n.coverLoadDemoBody,
          style: AppTheme.uiText(
            fontSize: 14,
            fontWeight: FontWeight.w400,
            color: AppColors.ink,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dlgCtx).pop(false),
            child: Text(l10n.bakiCancelButton),
          ),
          ElevatedButton(
            key: const ValueKey('confirm_load_demo_btn'),
            onPressed: () => Navigator.of(dlgCtx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.maroon,
              foregroundColor: AppColors.goldLight,
            ),
            child: Text(l10n.coverLoadDemoConfirm),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    await ref.read(ledgerRepositoryProvider).seedDemoLedger(user.uid);
    await ref.read(bakiRepositoryProvider).seedDemoBaki(user.uid);
    ref
        .read(milanNoteCountsProvider.notifier)
        .loadCounts(DemoSeedData.initialMilanNoteCounts);

    if (context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l10n.coverLoadDemoSuccess)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isBangla = Localizations.localeOf(context).languageCode == 'bn';

    final todayKey = ref.watch(todayDateKeyProvider);
    final todayDt = DateKey.parse(todayKey);
    final currentMonthKey = DateKey.monthOf(todayKey);
    final daysInMonth = DateKey.daysInMonth(todayDt.year, todayDt.month);

    final user = ref.watch(currentUserProvider);
    final profile = ref.watch(userProfileProvider).valueOrNull;
    final summaries = ref.watch(monthSummariesProvider).valueOrNull ?? const [];

    final rawName = (profile?.displayName.isNotEmpty == true)
        ? profile!.displayName
        : (user?.displayName.isNotEmpty == true ? user!.displayName : '');
    final displayName = rawName.isEmpty ? l10n.coverDefaultName : rawName;

    // Older months with entries (oldest -> newest) + current gold volume last.
    final shelfMonths = LedgerCalculator.buildShelfMonths(
      currentMonthKey: currentMonthKey,
      summaries: summaries,
    );
    if (shelfMonths.length != _lastShelfCount) {
      _lastShelfCount = shelfMonths.length;
      if (shelfMonths.length > 3) {
        _scrollShelfToEnd();
      }
    }

    final volumeText = BanglaFormatters.formatMonthYear(
      currentMonthKey,
      bangla: isBangla,
    );
    final pageText =
        '${BanglaFormatters.formatInt(todayDt.day, bangla: isBangla)} / '
        '${BanglaFormatters.formatInt(daysInMonth, bangla: isBangla)}';

    return Scaffold(
      backgroundColor: AppColors.maroon,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Red cloth diagonal twill weave + left darker stitched spine.
          const Positioned.fill(
            child: CustomPaint(painter: _ClothCoverPainter()),
          ),

          // Double gold border frame & cover content.
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(48, 34, 22, 34),
              child: Container(
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.gold, width: 1.5),
                ),
                padding: const EdgeInsets.all(5),
                child: Container(
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: AppColors.gold.withValues(alpha: 0.72),
                      width: 0.9,
                    ),
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      return SingleChildScrollView(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: constraints.maxHeight,
                          ),
                          child: IntrinsicHeight(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(
                                18,
                                34,
                                18,
                                22,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const _GoldDiamondRule(),
                                  const SizedBox(height: 16),
                                  GestureDetector(
                                    key: const ValueKey('cover_title_gesture'),
                                    onLongPress: kDebugMode
                                        ? () =>
                                              _confirmLoadDemoData(context, ref)
                                        : null,
                                    child: Text(
                                      l10n.appTitle,
                                      textAlign: TextAlign.center,
                                      style: AppTheme.ledgerText(
                                        fontSize: 44,
                                        color: AppColors.gold,
                                        height: 1.15,
                                      ).copyWith(
                                        shadows: const [
                                          Shadow(
                                            color: AppColors.titleShadow,
                                            offset: Offset(0, 2),
                                            blurRadius: 4,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    l10n.coverSubtitleEn,
                                    textAlign: TextAlign.center,
                                    style: AppTheme.uiText(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.goldLight,
                                      letterSpacing: 4.2,
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  Text(
                                    l10n.coverTagline,
                                    textAlign: TextAlign.center,
                                    style: AppTheme.uiText(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w400,
                                      color: AppColors.goldLight,
                                    ),
                                  ),
                                  const SizedBox(height: 24),
                                  _CoverLabelCard(
                                    nameLabel: l10n.coverLabelName,
                                    nameValue: displayName,
                                    nameSemanticsLabel:
                                        l10n.semanticsCoverNameTap(displayName),
                                    onTapName: () => _showAccountSheet(
                                      context,
                                      displayName: displayName,
                                      email: user?.email ?? '',
                                    ),
                                    volumeLabel: l10n.coverLabelVolume,
                                    volumeValue: volumeText,
                                    onTapVolume: () =>
                                        context.push('/month/$currentMonthKey'),
                                    pageLabel: l10n.coverLabelPage,
                                    pageValue: pageText,
                                    onTapPage: () => showDateJumpSearchSheet(
                                      context,
                                      initialDateKey: todayKey,
                                    ),
                                  ),
                                  const SizedBox(height: 24),
                                  Text(
                                    l10n.coverOldBooks,
                                    textAlign: TextAlign.center,
                                    style: AppTheme.uiText(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                      color: AppColors.goldLight,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Center(
                                    child: SingleChildScrollView(
                                      key: const ValueKey('cover_shelf_scroll'),
                                      controller: _shelfController,
                                      scrollDirection: Axis.horizontal,
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          for (var i = 0;
                                              i < shelfMonths.length;
                                              i++) ...[
                                            if (i > 0)
                                              const SizedBox(width: 10),
                                            _VolumeTile(
                                              key: ValueKey(
                                                'shelf_${shelfMonths[i]}',
                                              ),
                                              label: BanglaFormatters
                                                  .formatShortMonth(
                                                shelfMonths[i],
                                                bangla: isBangla,
                                              ),
                                              isCurrent: shelfMonths[i] ==
                                                  currentMonthKey,
                                              onTap: () {
                                                final targetDate =
                                                    DateKey.firstDayOfMonth(
                                                      shelfMonths[i],
                                                    );
                                                context.go('/page/$targetDate');
                                              },
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                  const Spacer(),
                                  const SizedBox(height: 18),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      minHeight: 48,
                                    ),
                                    child: OutlinedButton(
                                      key: const ValueKey('cover_bazar_list_btn'),
                                      onPressed: () => context.push('/list'),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: AppColors.gold,
                                        side: const BorderSide(
                                          color: AppColors.gold,
                                          width: 1.5,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 10,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                      ),
                                      child: Text(
                                        l10n.bazarListTitle,
                                        textAlign: TextAlign.center,
                                        style: AppTheme.uiText(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.gold,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      minHeight: 52,
                                    ),
                                    child: ElevatedButton(
                                      onPressed: () =>
                                          context.go('/page/$todayKey'),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppColors.gold,
                                        foregroundColor: AppColors.maroonDark,
                                        elevation: 0,
                                        shadowColor: Colors.transparent,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 12,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                      ),
                                      child: Text(
                                        l10n.coverOpenTodayButton,
                                        textAlign: TextAlign.center,
                                        style: AppTheme.uiText(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.maroonDark,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  const CreditFooter(
                                    key: ValueKey('cover_credit_footer'),
                                    tone: CreditFooterTone.maroon,
                                    showTopHairline: true,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),

          // Top-right solid gold bookmark ribbon (spec: 22w x 92h, right 56 from screen edge).
          const Positioned(
            top: 0,
            right: 56,
            child: IgnorePointer(
              child: SizedBox(
                width: 22,
                height: 92,
                child: CustomPaint(painter: _BookmarkRibbonPainter()),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Scrollable, paper-styled Khata Settings bottom sheet organized in 4 sections:
/// ভাষা, নিরাপত্তা, শুরুর টাকা, অ্যাকাউন্ট.
class _KhataSettingsSheet extends ConsumerStatefulWidget {
  const _KhataSettingsSheet({
    required this.displayName,
    required this.email,
  });

  final String displayName;
  final String email;

  @override
  ConsumerState<_KhataSettingsSheet> createState() =>
      _KhataSettingsSheetState();
}

class _KhataSettingsSheetState extends ConsumerState<_KhataSettingsSheet> {
  bool _deletingAccount = false;

  Future<void> _handleDeleteAccount(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final user = ref.read(currentUserProvider);
    if (user == null || _deletingAccount) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        backgroundColor: AppColors.paperWhite,
        title: Text(
          l10n.deleteAccountTitle,
          style: AppTheme.ledgerText(fontSize: 20, color: AppColors.khoroch),
        ),
        content: Text(
          l10n.deleteAccountConfirmBody,
          style: AppTheme.uiText(
            fontSize: 14.5,
            fontWeight: FontWeight.w400,
            color: AppColors.ink,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dlgCtx).pop(false),
            child: Text(l10n.bakiCancelButton),
          ),
          ElevatedButton(
            key: const ValueKey('delete_account_confirm_btn'),
            onPressed: () => Navigator.of(dlgCtx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.khoroch,
              foregroundColor: AppColors.paperWhite,
              elevation: 0,
            ),
            child: Text(l10n.writeDeleteConfirmAction),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    // Capture all dependencies BEFORE any awaits because deleting `users/{uid}`
    // can trigger GoRouter to redirect away and unmount this bottom sheet.
    final authRepo = ref.read(authRepositoryProvider);
    final ledgerRepo = ref.read(ledgerRepositoryProvider);
    final bakiRepo = ref.read(bakiRepositoryProvider);
    final milanRepo = ref.read(milanRepositoryProvider);
    final bazarRepo = ref.read(bazarListRepositoryProvider);
    final lockNotifier = ref.read(appLockProvider.notifier);
    final reminderNotifier = ref.read(dailyReminderProvider.notifier);
    final vaultNotifier = ref.read(encryptionVaultProvider.notifier);
    final onboardedStore = ref.read(onboardedUidStoreProvider);
    final authController = ref.read(authControllerProvider.notifier);
    final sessionEpoch = ref.read(sessionEpochProvider.notifier);
    final router = GoRouter.of(context);

    // Step (a): Re-authenticate FIRST before deleting any Firestore data.
    if (user.providerKind == AuthProviderKind.password) {
      final password = await showDialog<String>(
        context: context,
        builder: (_) => const _ReauthPasswordDialog(),
      );
      if (password == null) {
        showAppSnackBar(l10n.deleteAccountReauthCancelled);
        return;
      }
      if (mounted) setState(() => _deletingAccount = true);
      try {
        await authRepo.reauthenticateWithPassword(password);
      } on AuthFailure catch (e) {
        final msg = switch (e.code) {
          'cancelled' => l10n.deleteAccountReauthCancelled,
          'popup-blocked' => l10n.authErrorPopupBlocked,
          _ => l10n.deleteAccountReauthFailed,
        };
        showAppSnackBar(msg);
        if (mounted) setState(() => _deletingAccount = false);
        return;
      } catch (_) {
        showAppSnackBar(l10n.deleteAccountReauthFailed);
        if (mounted) setState(() => _deletingAccount = false);
        return;
      }
    } else {
      if (mounted) setState(() => _deletingAccount = true);
      try {
        await authRepo.reauthenticateWithGoogle();
      } on AuthFailure catch (e) {
        final msg = switch (e.code) {
          'cancelled' => l10n.deleteAccountReauthCancelled,
          'popup-blocked' => l10n.authErrorPopupBlocked,
          _ => l10n.deleteAccountReauthFailed,
        };
        showAppSnackBar(msg);
        if (mounted) setState(() => _deletingAccount = false);
        return;
      } catch (_) {
        showAppSnackBar(l10n.deleteAccountReauthFailed);
        if (mounted) setState(() => _deletingAccount = false);
        return;
      }
    }

    // Step (b): Re-auth succeeded -> delete Firestore subcollections then user doc.
    try {
      await ledgerRepo.deleteAllUserData(user.uid);
      await bakiRepo.clearUserBaki(user.uid);
      await milanRepo.clearUserReconciliations(user.uid);
      await bazarRepo.clearUserItems(user.uid);
      await lockNotifier.disableSilently();
      await reminderNotifier.disableSilently();
      await vaultNotifier.onSignOut();
      await onboardedStore.forget(user.uid);
    } catch (_) {
      showAppSnackBar(l10n.genericError);
      if (mounted) setState(() => _deletingAccount = false);
      return;
    }

    // Step (c): Delete the Firebase Auth user.
    try {
      await authRepo.deleteAccount();
      sessionEpoch.bump();
      if (context.mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
      router.go('/sign-in');
    } catch (_) {
      // Step (d): Data was already deleted, so sign out and inform user clearly.
      showAppSnackBar(l10n.deleteAccountDataDeletedAuthFailed);
      await authController.signOut();
      if (context.mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
      router.go('/sign-in');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final activeLocale = ref.watch(appLocaleProvider);
    final isBn = activeLocale.languageCode == 'bn';
    final caps = ref.watch(platformCapabilitiesProvider);
    final vaultState = ref.watch(encryptionVaultProvider);
    final showE2eeControls =
        vaultState.status == EncryptionVaultStatus.unlocked &&
        vaultState.envelope != null;
    final showSecuritySection =
        caps.supportsAppLock ||
        caps.supportsDailyReminder ||
        showE2eeControls;
    final lockState = ref.watch(appLockProvider);
    final reminderState = ref.watch(dailyReminderProvider);
    final profile =
        ref.watch(userProfileProvider).valueOrNull ?? const UserLedgerProfile();
    final maxHeight = MediaQuery.of(context).size.height * 0.86;

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Drag handle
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
                l10n.coverAccountSheetTitle,
                style: AppTheme.ledgerText(
                  fontSize: 22,
                  color: AppColors.maroon,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                widget.displayName,
                style: AppTheme.ledgerText(fontSize: 18, color: AppColors.ink),
              ),
              if (widget.email.isNotEmpty)
                Text(
                  widget.email,
                  style: AppTheme.uiText(
                    fontSize: 13,
                    fontWeight: FontWeight.w400,
                    color: AppColors.muted,
                  ),
                ),
              const SizedBox(height: 16),

              // Section 1: ভাষা
              _SettingsSectionHeader(title: l10n.coverLanguageLabel),
              const SizedBox(height: 8),
              SegmentedToggle<String>(
                borderRadius: 10,
                fontSize: 14.5,
                selected: isBn ? 'bn' : 'en',
                options: [
                  SegmentedOption(
                    key: const ValueKey('lang_bn_btn'),
                    value: 'bn',
                    label: l10n.coverLangBangla,
                    activeColor: AppColors.ink,
                  ),
                  SegmentedOption(
                    key: const ValueKey('lang_en_btn'),
                    value: 'en',
                    label: l10n.coverLangEnglish,
                    activeColor: AppColors.ink,
                  ),
                ],
                onChanged: (code) => ref
                    .read(appLocaleProvider.notifier)
                    .setLocale(Locale(code)),
              ),
              const SizedBox(height: 18),

              // Section 2: নিরাপত্তা (App Lock + Daily Reminder — mobile only)
              if (showSecuritySection) ...[
                _SettingsSectionHeader(title: l10n.settingsSectionSecurity),
                const SizedBox(height: 8),
                _SettingsPaperCard(
                  children: [
                    // B3: অ্যাপ লক
                    if (caps.supportsAppLock)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    l10n.appLockTitle,
                                    style: AppTheme.uiText(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      color: lockState.deviceSupported
                                          ? AppColors.ink
                                          : AppColors.muted,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    lockState.deviceSupported
                                        ? l10n.appLockHelperEnabled
                                        : l10n.appLockHelperUnavailable,
                                    key: const ValueKey('app_lock_helper_text'),
                                    style: AppTheme.uiText(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w400,
                                      color: AppColors.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Switch(
                              key: const ValueKey('app_lock_switch'),
                              value: lockState.enabled,
                              activeTrackColor: AppColors.maroon,
                              activeThumbColor: AppColors.goldLight,
                              onChanged: lockState.deviceSupported
                                  ? (next) async {
                                      final ok = await ref
                                          .read(appLockProvider.notifier)
                                          .setEnabled(
                                            next,
                                            reason: l10n.appLockAuthReason,
                                          );
                                      if (!ok && next) {
                                        showAppSnackBar(l10n.appLockAuthFailed);
                                      }
                                    }
                                  : null,
                            ),
                          ],
                        ),
                      ),
                    if (caps.supportsAppLock && caps.supportsDailyReminder)
                      const Divider(
                        height: 1,
                        thickness: 1,
                        color: AppColors.ruleTan,
                      ),

                    // B6: রোজ মনে করিয়ে দিন
                    if (caps.supportsDailyReminder) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                l10n.reminderTitle,
                                style: AppTheme.uiText(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.ink,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Switch(
                              key: const ValueKey('reminder_switch'),
                              value: reminderState.enabled,
                              activeTrackColor: AppColors.maroon,
                              activeThumbColor: AppColors.goldLight,
                              onChanged: (next) async {
                                final ok = await ref
                                    .read(dailyReminderProvider.notifier)
                                    .setEnabled(
                                      next,
                                      title: l10n.appTitle,
                                      body: l10n.reminderNotificationBody,
                                      channelName: l10n.reminderChannelName,
                                      channelDescription:
                                          l10n.reminderChannelDesc,
                                    );
                                if (!ok && next) {
                                  showAppSnackBar(
                                    l10n.reminderPermissionDenied,
                                  );
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                      const Divider(
                        height: 1,
                        thickness: 1,
                        color: AppColors.ruleTan,
                      ),
                      InkWell(
                        key: const ValueKey('reminder_time_row'),
                        onTap: () async {
                          final picked = await showTimePicker(
                            context: context,
                            initialTime: TimeOfDay(
                              hour: reminderState.hour,
                              minute: reminderState.minute,
                            ),
                          );
                          if (picked != null) {
                            await ref
                                .read(dailyReminderProvider.notifier)
                                .setTime(
                                  hour: picked.hour,
                                  minute: picked.minute,
                                  title: l10n.appTitle,
                                  body: l10n.reminderNotificationBody,
                                  channelName: l10n.reminderChannelName,
                                  channelDescription: l10n.reminderChannelDesc,
                                );
                          }
                        },
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 48),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    l10n.reminderTimeLabel,
                                    style: AppTheme.uiText(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w500,
                                      color: AppColors.muted,
                                    ),
                                  ),
                                ),
                                Text(
                                  BanglaFormatters.formatTimeOfDay(
                                    reminderState.hour,
                                    reminderState.minute,
                                    bangla: isBn,
                                  ),
                                  key: const ValueKey('reminder_time_text'),
                                  style: AppTheme.ledgerText(
                                    fontSize: 16.5,
                                    color: AppColors.ink,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                const Icon(
                                  Icons.chevron_right,
                                  size: 18,
                                  color: AppColors.muted,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                    if (showE2eeControls) ...[
                      if (caps.supportsAppLock || caps.supportsDailyReminder)
                        const Divider(
                          height: 1,
                          thickness: 1,
                          color: AppColors.ruleTan,
                        ),
                      if (caps.supportsSecureDekCaching) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      l10n.e2eeRememberDeviceTitle,
                                      style: AppTheme.uiText(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.ink,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      l10n.e2eeRememberDeviceHelper,
                                      style: AppTheme.uiText(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w400,
                                        color: AppColors.muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Switch(
                                key: const ValueKey(
                                  'settings_e2ee_remember_switch',
                                ),
                                value: vaultState.rememberOnDevice,
                                activeTrackColor: AppColors.maroon,
                                activeThumbColor: AppColors.goldLight,
                                onChanged: (next) => ref
                                    .read(encryptionVaultProvider.notifier)
                                    .setRememberOnDevice(next),
                              ),
                            ],
                          ),
                        ),
                        const Divider(
                          height: 1,
                          thickness: 1,
                          color: AppColors.ruleTan,
                        ),
                      ],
                      InkWell(
                        key: const ValueKey('settings_change_passphrase_row'),
                        onTap: () {
                          Navigator.of(context).pop();
                          showChangePassphraseSheet(context);
                        },
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 50),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.key_outlined,
                                  size: 20,
                                  color: AppColors.ink,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    l10n.e2eeChangePassphraseTitle,
                                    style: AppTheme.uiText(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                ),
                                const Icon(
                                  Icons.chevron_right,
                                  size: 20,
                                  color: AppColors.muted,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 18),
              ],

              // Section 3: শুরুর টাকা
              _SettingsSectionHeader(title: l10n.settingsSectionOpening),
              const SizedBox(height: 8),
              _SettingsPaperCard(
                children: [
                  InkWell(
                    key: const ValueKey('settings_opening_balances_row'),
                    onTap: () {
                      Navigator.of(context).pop();
                      showOpeningBalancesEditSheet(
                        context,
                        currentProfile: profile,
                      );
                    },
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 54),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.account_balance_wallet_outlined,
                              size: 20,
                              color: AppColors.ink,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    l10n.openingEditTitle,
                                    style: AppTheme.uiText(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                  Text(
                                    l10n.openingEditSubtitle,
                                    style: AppTheme.uiText(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w400,
                                      color: AppColors.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right,
                              size: 20,
                              color: AppColors.muted,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // Section 3b: ব্যাকআপ ও পুনরুদ্ধার (Android & Web)
              _SettingsSectionHeader(title: l10n.settingsSectionBackup),
              const SizedBox(height: 8),
              _SettingsPaperCard(
                children: [
                  InkWell(
                    key: const ValueKey('settings_backup_download_row'),
                    onTap: _deletingAccount
                        ? null
                        : () => showBackupDownloadFlow(context, ref),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 54),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.download_outlined,
                              size: 20,
                              color: AppColors.ink,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    l10n.backupDownloadTitle,
                                    style: AppTheme.uiText(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                  Text(
                                    l10n.backupDownloadWarning,
                                    style: AppTheme.uiText(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w400,
                                      color: AppColors.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right,
                              size: 20,
                              color: AppColors.muted,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const Divider(
                    height: 1,
                    thickness: 1,
                    color: AppColors.ruleTan,
                  ),
                  InkWell(
                    key: const ValueKey('settings_backup_restore_row'),
                    onTap: _deletingAccount
                        ? null
                        : () => showRestoreBackupFlow(context, ref),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 54),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.restore_outlined,
                              size: 20,
                              color: AppColors.ink,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    l10n.backupRestoreTitle,
                                    style: AppTheme.uiText(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                  Text(
                                    l10n.backupRestoreSubtitle,
                                    style: AppTheme.uiText(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w400,
                                      color: AppColors.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right,
                              size: 20,
                              color: AppColors.muted,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // Section 4: অ্যাকাউন্ট (Sign out + Delete Account)
              _SettingsSectionHeader(title: l10n.settingsSectionAccount),
              const SizedBox(height: 8),
              _SettingsPaperCard(
                children: [
                  InkWell(
                    key: const ValueKey('cover_sign_out_btn'),
                    onTap: _deletingAccount
                        ? null
                        : () async {
                            final vaultNotifier = ref.read(
                              encryptionVaultProvider.notifier,
                            );
                            final authController = ref.read(
                              authControllerProvider.notifier,
                            );
                            Navigator.of(context).pop();
                            await vaultNotifier.onSignOut();
                            await authController.signOut();
                          },
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 50),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.logout,
                              size: 20,
                              color: AppColors.ink,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                l10n.coverSignOutButton,
                                style: AppTheme.uiText(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const Divider(
                    height: 1,
                    thickness: 1,
                    color: AppColors.ruleTan,
                  ),
                  InkWell(
                    key: const ValueKey('settings_delete_account_row'),
                    onTap: _deletingAccount
                        ? null
                        : () => _handleDeleteAccount(context),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 50),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.delete_forever_outlined,
                              size: 20,
                              color: AppColors.khoroch,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                l10n.deleteAccountTitle,
                                style: AppTheme.uiText(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.khoroch,
                                ),
                              ),
                            ),
                            if (_deletingAccount)
                              const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.khoroch,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _SettingsPaperCard(
                children: [
                  InkWell(
                    key: const ValueKey('settings_about_row'),
                    onTap: _deletingAccount
                        ? null
                        : () {
                            Navigator.of(context).pop();
                            showAboutKhataSheet(context);
                          },
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 50),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.info_outline,
                              size: 20,
                              color: AppColors.ink,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                l10n.aboutAppTitle,
                                style: AppTheme.uiText(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.ink,
                                ),
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right,
                              size: 20,
                              color: AppColors.muted,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReauthPasswordDialog extends StatefulWidget {
  const _ReauthPasswordDialog();

  @override
  State<_ReauthPasswordDialog> createState() => _ReauthPasswordDialogState();
}

class _ReauthPasswordDialogState extends State<_ReauthPasswordDialog> {
  final _ctrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      backgroundColor: AppColors.paperWhite,
      title: Text(
        l10n.deleteAccountReauthTitle,
        style: AppTheme.ledgerText(fontSize: 20, color: AppColors.maroon),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.deleteAccountReauthPasswordBody,
            style: AppTheme.uiText(
              fontSize: 13.5,
              fontWeight: FontWeight.w400,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('reauth_password_field'),
            controller: _ctrl,
            obscureText: true,
            autofocus: true,
            decoration: InputDecoration(labelText: l10n.authPasswordLabel),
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
          key: const ValueKey('reauth_cancel_btn'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.bakiCancelButton),
        ),
        ElevatedButton(
          key: const ValueKey('reauth_confirm_btn'),
          onPressed: () {
            if (_ctrl.text.isEmpty) {
              setState(() => _error = l10n.authErrorShortPassword);
              return;
            }
            Navigator.of(context).pop(_ctrl.text);
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.khoroch,
            foregroundColor: AppColors.paperWhite,
            elevation: 0,
          ),
          child: Text(l10n.bakiSettleConfirm),
        ),
      ],
    );
  }
}

class _SettingsSectionHeader extends StatelessWidget {
  const _SettingsSectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: AppTheme.uiText(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: AppColors.muted,
      ),
    );
  }
}

class _SettingsPaperCard extends StatelessWidget {
  const _SettingsPaperCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.paperWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border, width: 1),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }
}

class _GoldDiamondRule extends StatelessWidget {
  const _GoldDiamondRule();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 44,
          height: 1,
          color: AppColors.gold.withValues(alpha: 0.78),
        ),
        const SizedBox(width: 10),
        Transform.rotate(
          angle: 0.785398,
          child: Container(
            width: 8,
            height: 8,
            color: AppColors.gold,
          ),
        ),
        const SizedBox(width: 10),
        Container(
          width: 44,
          height: 1,
          color: AppColors.gold.withValues(alpha: 0.78),
        ),
      ],
    );
  }
}

class _CoverLabelCard extends StatelessWidget {
  const _CoverLabelCard({
    required this.nameLabel,
    required this.nameValue,
    required this.nameSemanticsLabel,
    required this.onTapName,
    required this.volumeLabel,
    required this.volumeValue,
    required this.onTapVolume,
    required this.pageLabel,
    required this.pageValue,
    required this.onTapPage,
  });

  final String nameLabel;
  final String nameValue;
  final String nameSemanticsLabel;
  final VoidCallback onTapName;
  final String volumeLabel;
  final String volumeValue;
  final VoidCallback onTapVolume;
  final String pageLabel;
  final String pageValue;
  final VoidCallback onTapPage;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
      decoration: BoxDecoration(
        color: AppColors.paperWhite,
        borderRadius: BorderRadius.circular(2),
        boxShadow: const [
          BoxShadow(
            color: AppColors.cardShadow,
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          Semantics(
            button: true,
            label: nameSemanticsLabel,
            child: InkWell(
              key: const ValueKey('cover_name_row'),
              onTap: onTapName,
              borderRadius: BorderRadius.circular(4),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: _LabelRow(label: nameLabel, value: nameValue),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Semantics(
            button: true,
            label: '$volumeLabel $volumeValue',
            child: InkWell(
              key: const ValueKey('cover_volume_row'),
              onTap: onTapVolume,
              borderRadius: BorderRadius.circular(4),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: _LabelRow(label: volumeLabel, value: volumeValue),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Semantics(
            button: true,
            label: '$pageLabel $pageValue',
            child: InkWell(
              key: const ValueKey('cover_page_row'),
              onTap: onTapPage,
              borderRadius: BorderRadius.circular(4),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: _LabelRow(label: pageLabel, value: pageValue),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LabelRow extends StatelessWidget {
  const _LabelRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 52, maxWidth: 68),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 4, right: 6),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.uiText(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: AppColors.muted,
              ),
            ),
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: AppTheme.ledgerText(
                  fontSize: 19,
                  color: AppColors.ink,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              const SizedBox(
                height: 1.5,
                width: double.infinity,
                child: CustomPaint(painter: _DottedLinePainter()),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _VolumeTile extends StatelessWidget {
  const _VolumeTile({
    super.key,
    required this.label,
    required this.isCurrent,
    required this.onTap,
  });

  final String label;
  final bool isCurrent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isCurrent ? AppColors.gold : AppColors.maroonDark,
      borderRadius: BorderRadius.circular(5),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(5),
        child: Container(
          constraints: const BoxConstraints(minWidth: 56, minHeight: 66),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(5),
            border: Border.all(
              color: isCurrent
                  ? AppColors.gold
                  : AppColors.gold.withValues(alpha: 0.72),
              width: 1,
            ),
          ),
          child: Text(
            label,
            style: AppTheme.uiText(
              fontSize: 13.5,
              fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
              color: isCurrent ? AppColors.maroonDark : AppColors.goldLight,
            ),
          ),
        ),
      ),
    );
  }
}

class _ClothCoverPainter extends CustomPainter {
  const _ClothCoverPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()..color = AppColors.maroon;
    canvas.drawRect(Offset.zero & size, bgPaint);

    final weavePaint = Paint()
      ..color = AppColors.maroonDark.withValues(alpha: 0.34)
      ..strokeWidth = 1.1;
    const step = 7.0;
    for (var x = -size.height; x < size.width + size.height; x += step) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(x + size.height, size.height),
        weavePaint,
      );
    }

    const spineWidth = 28.0;
    final spinePaint = Paint()..color = AppColors.maroonDark;
    canvas.drawRect(Rect.fromLTWH(0, 0, spineWidth, size.height), spinePaint);

    final creasePaint = Paint()
      ..color = AppColors.spineCrease
      ..strokeWidth = 2;
    canvas.drawLine(
      Offset(spineWidth, 0),
      Offset(spineWidth, size.height),
      creasePaint,
    );

    final stitchPaint = Paint()
      ..color = AppColors.gold.withValues(alpha: 0.8)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.butt;
    const dashLen = 7.0;
    const dashGap = 6.0;
    const stitchX = 18.0;
    for (var y = 18.0; y < size.height - 18.0; y += dashLen + dashGap) {
      canvas.drawLine(
        Offset(stitchX, y),
        Offset(stitchX, (y + dashLen).clamp(0, size.height - 18.0)),
        stitchPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _BookmarkRibbonPainter extends CustomPainter {
  const _BookmarkRibbonPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height)
      ..lineTo(size.width / 2, size.height - 15)
      ..lineTo(0, size.height)
      ..close();

    canvas.drawShadow(path, AppColors.ribbonShadow, 4, false);

    final paint = Paint()..color = AppColors.gold;

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _DottedLinePainter extends CustomPainter {
  const _DottedLinePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.muted.withValues(alpha: 0.6)
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;

    const spacing = 4.0;
    for (var x = 0.0; x < size.width; x += spacing) {
      canvas.drawCircle(Offset(x, size.height / 2), 0.7, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

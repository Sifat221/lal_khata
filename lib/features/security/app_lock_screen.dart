import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../l10n/app_localizations.dart';
import 'app_lock.dart';

/// Full-screen maroon cloth lock screen shown on app start and after >30s in
/// background when App Lock is enabled.
class AppLockScreen extends ConsumerWidget {
  const AppLockScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final lockState = ref.watch(appLockProvider);

    return Scaffold(
      key: const ValueKey('app_lock_screen'),
      backgroundColor: AppColors.maroon,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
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
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Spacer(),
                  const Icon(
                    Icons.lock_outline,
                    size: 40,
                    color: AppColors.gold,
                  ),
                  const SizedBox(height: 18),
                  Text(
                    l10n.appTitle,
                    textAlign: TextAlign.center,
                    style: AppTheme.ledgerText(
                      fontSize: 42,
                      color: AppColors.gold,
                      height: 1.15,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    l10n.appLockLockedText,
                    textAlign: TextAlign.center,
                    style: AppTheme.uiText(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: AppColors.goldLight,
                    ),
                  ),
                  if (lockState.authFailed) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.maroonDark,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.gold, width: 1),
                      ),
                      child: Text(
                        l10n.appLockAuthFailed,
                        key: const ValueKey('app_lock_error_text'),
                        textAlign: TextAlign.center,
                        style: AppTheme.uiText(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.goldLight,
                        ),
                      ),
                    ),
                  ],
                  const Spacer(),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 52),
                    child: ElevatedButton(
                      key: const ValueKey('app_lock_unlock_btn'),
                      onPressed: () => ref
                          .read(appLockProvider.notifier)
                          .unlock(reason: l10n.appLockAuthReason),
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
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: Text(
                        l10n.appLockUnlockButton,
                        style: AppTheme.uiText(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: AppColors.maroonDark,
                        ),
                      ),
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

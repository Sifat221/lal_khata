import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Maroon cloth-bound startup splash shown while the first auth state (and
/// initial cached profile check) resolves, preventing any flash of `/sign-in`
/// or `/welcome` on cold start, web reload, or installed-PWA launch.
class KhataSplashScreen extends StatelessWidget {
  const KhataSplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      key: const ValueKey('khata_startup_splash'),
      backgroundColor: AppColors.maroon,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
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
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 38,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        l10n.appTitle,
                        textAlign: TextAlign.center,
                        style: AppTheme.ledgerText(
                          fontSize: 40,
                          color: AppColors.gold,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        l10n.coverSubtitleEn,
                        textAlign: TextAlign.center,
                        style: AppTheme.uiText(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.goldLight,
                          letterSpacing: 3.6,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        l10n.coverTagline,
                        textAlign: TextAlign.center,
                        style: AppTheme.uiText(
                          fontSize: 14,
                          fontWeight: FontWeight.w400,
                          color: AppColors.goldLight,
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

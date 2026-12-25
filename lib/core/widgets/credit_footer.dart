import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../features/auth/presentation/auth_providers.dart';
import '../../l10n/app_localizations.dart';
import '../app_credits.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../utils/date_key.dart';

/// Visual surface tone for [CreditFooter], mapped strictly to [AppColors]
/// tokens with verified WCAG 2.1 contrast (>= 4.5:1 text, >= 3:1 heart icon).
enum CreditFooterTone {
  /// Gold-light text (`7.76:1`) and gold heart (`6.32:1`) on `AppColors.maroon`.
  maroon,

  /// Ink (`9.90:1`/`10.50:1`) and muted (`6.00:1`/`6.36:1`) text with
  /// `marginRed` heart (`4.65:1`/`4.93:1`) on `AppColors.paper` / `paperWhite`.
  paper,
}

typedef ExternalUrlLauncher = Future<bool> Function(Uri uri);

/// Launches external web URLs (external browser on mobile, new tab on web).
/// Overridable in tests.
final externalUrlLauncherProvider = Provider<ExternalUrlLauncher>(
  (ref) => (uri) => launchUrl(
    uri,
    mode: LaunchMode.externalApplication,
    webOnlyWindowName: '_blank',
  ),
);

/// Compact two-line imprint footer shown on Cover, Sign-in, Welcome, and the
/// About sheet. Never intercepts taps when [ignorePointer] is true, and hides
/// automatically while the soft keyboard is open when [hideWhenKeyboardOpen]
/// is true.
class CreditFooter extends ConsumerWidget {
  const CreditFooter({
    super.key,
    required this.tone,
    this.showTopHairline = false,
    this.hideWhenKeyboardOpen = false,
    this.ignorePointer = true,
  });

  final CreditFooterTone tone;
  final bool showTopHairline;
  final bool hideWhenKeyboardOpen;
  final bool ignorePointer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (hideWhenKeyboardOpen && MediaQuery.viewInsetsOf(context).bottom > 0) {
      return const SizedBox.shrink();
    }

    final l10n = AppLocalizations.of(context);
    final isBangla = Localizations.localeOf(context).languageCode == 'bn';
    final todayKey = ref.watch(todayDateKeyProvider);
    final currentYear = DateKey.parse(todayKey).year;
    final yearsText = AppCredits.formatYearSpan(currentYear, bangla: isBangla);
    final line1 = l10n.creditCopyrightLine(yearsText, AppCredits.ownerName);

    final Color line1Color;
    final Color line2Color;
    final Color heartColor;
    switch (tone) {
      case CreditFooterTone.maroon:
        line1Color = AppColors.goldLight;
        line2Color = AppColors.goldLight;
        heartColor = AppColors.gold;
      case CreditFooterTone.paper:
        line1Color = AppColors.ink;
        line2Color = AppColors.muted;
        heartColor = AppColors.marginRed;
    }

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showTopHairline) ...[
          Container(
            key: const ValueKey('credit_footer_hairline'),
            height: 0.9,
            color: AppColors.gold.withValues(alpha: 0.45),
          ),
          const SizedBox(height: 10),
        ],
        Semantics(
          container: true,
          label: line1,
          excludeSemantics: true,
          child: Text(
            line1,
            key: const ValueKey('credit_footer_line1'),
            textAlign: TextAlign.center,
            style: AppTheme.uiText(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: line1Color,
              height: 1.4,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Semantics(
          container: true,
          label: l10n.creditEngineeredSemantics,
          excludeSemantics: true,
          child: Text.rich(
            TextSpan(
              style: AppTheme.uiText(
                fontSize: 11,
                fontWeight: FontWeight.w400,
                color: line2Color,
                height: 1.4,
              ),
              children: [
                TextSpan(text: l10n.creditEngineeredPrefix),
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: ExcludeSemantics(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Icon(
                        Icons.favorite,
                        key: const ValueKey('credit_footer_heart_icon'),
                        size: 12,
                        color: heartColor,
                      ),
                    ),
                  ),
                ),
                TextSpan(text: l10n.creditEngineeredSuffix),
              ],
            ),
            key: const ValueKey('credit_footer_line2'),
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );

    return IgnorePointer(ignoring: ignorePointer, child: content);
  }
}

/// Opens the paper-themed "এই অ্যাপ সম্পর্কে" bottom sheet from Cover settings.
Future<void> showAboutKhataSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.paper,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => const AboutKhataSheet(),
  );
}

class AboutKhataSheet extends ConsumerWidget {
  const AboutKhataSheet({super.key});

  Future<void> _openGithub(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
  ) async {
    final launcher = ref.read(externalUrlLauncherProvider);
    final ok = await launcher(Uri.parse(AppCredits.githubUrl));
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l10n.aboutGithubOpenError)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final maxHeight = MediaQuery.of(context).size.height * 0.85;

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
                l10n.aboutAppTitle,
                style: AppTheme.ledgerText(
                  fontSize: 22,
                  color: AppColors.maroon,
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
                decoration: BoxDecoration(
                  color: AppColors.paperWhite,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border, width: 1),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      l10n.appTitle,
                      textAlign: TextAlign.center,
                      style: AppTheme.ledgerText(
                        fontSize: 28,
                        color: AppColors.maroon,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.coverSubtitleEn,
                      textAlign: TextAlign.center,
                      style: AppTheme.uiText(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.muted,
                        letterSpacing: 3.2,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n.aboutVersionLabel(AppCredits.appVersion),
                      key: const ValueKey('about_version_text'),
                      textAlign: TextAlign.center,
                      style: AppTheme.uiText(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Divider(
                      height: 1,
                      thickness: 1,
                      color: AppColors.ruleTan,
                    ),
                    const SizedBox(height: 14),
                    const CreditFooter(
                      key: ValueKey('about_credit_footer'),
                      tone: CreditFooterTone.paper,
                      ignorePointer: false,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: OutlinedButton.icon(
                  key: const ValueKey('about_github_btn'),
                  onPressed: () => _openGithub(context, ref, l10n),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.ink,
                    side: const BorderSide(color: AppColors.ink, width: 1.2),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(Icons.open_in_new, size: 18),
                  label: Text(
                    l10n.aboutGithubLabel,
                    style: AppTheme.uiText(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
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

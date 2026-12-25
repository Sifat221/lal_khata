import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/bangla_formatters.dart';
import '../../../core/widgets/credit_footer.dart';
import '../../../core/widgets/maroon_header.dart';
import '../../../l10n/app_localizations.dart';
import '../../ledger/domain/ledger_models.dart';
import '../../ledger/presentation/ledger_providers.dart';
import '../../ledger/presentation/opening_balances_sheet.dart';
import 'auth_providers.dart';

/// First-time onboarding screen (`/welcome`, section 12.2).
///
/// Collects the user's name and three opening balances (`হাতে নগদ`, `বিকাশ`,
/// `কার্ড`) and creates `users/{uid}` in Firestore.
class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  final _nameController = TextEditingController();
  final _cashController = TextEditingController();
  final _bkashController = TextEditingController();
  final _cardController = TextEditingController();

  String? _errorText;
  bool _initializedName = false;

  @override
  void dispose() {
    _nameController.dispose();
    _cashController.dispose();
    _bkashController.dispose();
    _cardController.dispose();
    super.dispose();
  }

  void _submit(AppLocalizations l10n) {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _errorText = l10n.authErrorEnterName);
      return;
    }
    setState(() => _errorText = null);

    final user = ref.read(currentUserProvider);
    if (user == null) return;

    final profile = UserLedgerProfile(
      displayName: name,
      openingCashPaisa: BanglaFormatters.parseTakaToPaisa(_cashController.text),
      openingBkashPaisa: BanglaFormatters.parseTakaToPaisa(
        _bkashController.text,
      ),
      openingCardPaisa: BanglaFormatters.parseTakaToPaisa(_cardController.text),
      openingDate: ref.read(todayDateKeyProvider),
    );

    ref.read(ledgerRepositoryProvider).saveProfile(user.uid, profile);
  }

  Future<void> _openKeypadFor(
    TextEditingController controller,
    String title,
    String keyPrefix,
  ) async {
    final initial = BanglaFormatters.parseTakaToPaisa(controller.text);
    final result = await showBanglaAmountKeypadSheet(
      context,
      title: title,
      initialPaisa: initial,
      keyPrefix: keyPrefix,
    );
    if (result != null && mounted) {
      final whole = result ~/ 100;
      final rem = result % 100;
      controller.text = result == 0
          ? ''
          : (rem == 0 ? '$whole' : '$whole.${rem.toString().padLeft(2, '0')}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final user = ref.watch(currentUserProvider);

    if (!_initializedName && user != null && user.displayName.isNotEmpty) {
      _nameController.text = user.displayName;
      _initializedName = true;
    }

    return Scaffold(
      backgroundColor: AppColors.paper,
      body: Column(
        children: [
          MaroonHeader(
            title: l10n.welcomeTitle,
            subtitle: l10n.welcomeSubtitle,
          ),
          Expanded(
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: AppColors.paperWhite,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.border, width: 1),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextField(
                              key: const ValueKey('welcome_name_field'),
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
                                fontSize: 19,
                                color: AppColors.ink,
                              ),
                              decoration: InputDecoration(
                                labelText: l10n.welcomeNameLabel,
                                hintText: l10n.welcomeNameHint,
                              ),
                            ),
                            const SizedBox(height: 22),
                            Text(
                              l10n.welcomeOpeningSection,
                              style: AppTheme.uiText(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.muted,
                              ),
                            ),
                            const SizedBox(height: 12),
                            _OpeningBalanceField(
                              fieldKey: const ValueKey('welcome_cash_field'),
                              controller: _cashController,
                              label: l10n.welcomeOpeningCash,
                              icon: Icons.payments_outlined,
                              onOpenKeypad: () => _openKeypadFor(
                                _cashController,
                                l10n.welcomeOpeningCash,
                                'welcome_cash_kp',
                              ),
                            ),
                            const SizedBox(height: 12),
                            _OpeningBalanceField(
                              fieldKey: const ValueKey('welcome_bkash_field'),
                              controller: _bkashController,
                              label: l10n.welcomeOpeningBkash,
                              icon: Icons.phone_android_outlined,
                              onOpenKeypad: () => _openKeypadFor(
                                _bkashController,
                                l10n.welcomeOpeningBkash,
                                'welcome_bkash_kp',
                              ),
                            ),
                            const SizedBox(height: 12),
                            _OpeningBalanceField(
                              fieldKey: const ValueKey('welcome_card_field'),
                              controller: _cardController,
                              label: l10n.welcomeOpeningCard,
                              icon: Icons.credit_card_outlined,
                              textInputAction: TextInputAction.done,
                              onOpenKeypad: () => _openKeypadFor(
                                _cardController,
                                l10n.welcomeOpeningCard,
                                'welcome_card_kp',
                              ),
                            ),
                            if (_errorText != null) ...[
                              const SizedBox(height: 14),
                              Text(
                                _errorText!,
                                style: AppTheme.uiText(
                                  fontSize: 13,
                                  color: AppColors.khoroch,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        height: 52,
                        child: ElevatedButton(
                          key: const ValueKey('welcome_submit_button'),
                          onPressed: () => _submit(l10n),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.maroon,
                            foregroundColor: AppColors.goldLight,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Text(
                            l10n.welcomeStartButton,
                            style: AppTheme.uiText(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.goldLight,
                            ),
                          ),
                        ),
                      ),
                      if (MediaQuery.viewInsetsOf(context).bottom == 0)
                        const Padding(
                          padding: EdgeInsets.only(top: 16),
                          child: CreditFooter(
                            key: ValueKey('welcome_credit_footer'),
                            tone: CreditFooterTone.paper,
                            hideWhenKeyboardOpen: true,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OpeningBalanceField extends StatelessWidget {
  const _OpeningBalanceField({
    required this.fieldKey,
    required this.controller,
    required this.label,
    required this.icon,
    required this.onOpenKeypad,
    this.textInputAction = TextInputAction.next,
  });

  final Key fieldKey;
  final TextEditingController controller;
  final String label;
  final IconData icon;
  final VoidCallback onOpenKeypad;
  final TextInputAction textInputAction;

  @override
  Widget build(BuildContext context) {
    final isBangla = Localizations.localeOf(context).languageCode == 'bn';
    return TextField(
      key: fieldKey,
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textInputAction: textInputAction,
      style: AppTheme.ledgerText(fontSize: 19, color: AppColors.ink),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 20, color: AppColors.muted),
        prefixText: '৳ ',
        prefixStyle: AppTheme.ledgerText(fontSize: 19, color: AppColors.ink),
        hintText: BanglaFormatters.formatInt(0, bangla: isBangla),
        suffixIcon: SizedBox(
          width: 44,
          height: 44,
          child: IconButton(
            onPressed: onOpenKeypad,
            icon: const Icon(
              Icons.dialpad,
              size: 19,
              color: AppColors.muted,
            ),
          ),
        ),
      ),
    );
  }
}

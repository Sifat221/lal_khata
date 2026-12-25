import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/platform_capabilities.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/bangla_formatters.dart';
import '../../../core/utils/date_key.dart';
import '../../../core/widgets/bangla_keypad.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/presentation/auth_providers.dart';
import '../data/ledger_repository.dart' show OpeningDateViolationException;
import '../domain/ledger_models.dart';
import 'ledger_providers.dart';

/// Opens a paper-themed Bangla keypad sheet to edit a single Taka amount.
/// Returns the updated poisha value or `null` if cancelled.
Future<int?> showBanglaAmountKeypadSheet(
  BuildContext context, {
  required String title,
  required int initialPaisa,
  String keyPrefix = 'opening_keypad',
}) {
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.paper,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _BanglaAmountKeypadSheet(
      title: title,
      initialPaisa: initialPaisa,
      keyPrefix: keyPrefix,
    ),
  );
}

/// Opens the B4 `শুরুর টাকা` edit sheet from Cover Settings.
Future<void> showOpeningBalancesEditSheet(
  BuildContext context, {
  required UserLedgerProfile currentProfile,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.paper,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _OpeningBalancesEditSheet(currentProfile: currentProfile),
  );
}

String _paisaToRaw(int paisa) {
  if (paisa <= 0) return '';
  final whole = paisa ~/ 100;
  final rem = paisa % 100;
  return rem == 0 ? '$whole' : '$whole.${rem.toString().padLeft(2, '0')}';
}

class _BanglaAmountKeypadSheet extends ConsumerStatefulWidget {
  const _BanglaAmountKeypadSheet({
    required this.title,
    required this.initialPaisa,
    required this.keyPrefix,
  });

  final String title;
  final int initialPaisa;
  final String keyPrefix;

  @override
  ConsumerState<_BanglaAmountKeypadSheet> createState() =>
      _BanglaAmountKeypadSheetState();
}

class _BanglaAmountKeypadSheetState
    extends ConsumerState<_BanglaAmountKeypadSheet> {
  late String _raw;

  @override
  void initState() {
    super.initState();
    _raw = _paisaToRaw(widget.initialPaisa);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isBangla = Localizations.localeOf(context).languageCode == 'bn';

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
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
                widget.title,
                style: AppTheme.ledgerText(
                  fontSize: 21,
                  color: AppColors.maroon,
                ),
              ),
              const SizedBox(height: 10),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  BanglaFormatters.formatRawAmountInput(_raw, bangla: isBangla),
                  key: ValueKey('${widget.keyPrefix}_display'),
                  textAlign: TextAlign.center,
                  style: AppTheme.ledgerText(
                    fontSize: 40,
                    color: AppColors.ink,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              BanglaKeypad(
                keyPrefix: widget.keyPrefix,
                buttonHeight: 48,
                isBangla: isBangla,
                backspaceTooltip: l10n.backspaceTooltip,
                enablePhysicalKeyboard: ref
                    .watch(platformCapabilitiesProvider)
                    .supportsPhysicalKeyboardKeypad,
                onDigit: (d) =>
                    setState(() => _raw = BanglaKeypad.appendDigit(_raw, d)),
                onDecimal: () =>
                    setState(() => _raw = BanglaKeypad.appendDecimal(_raw)),
                onBackspace: () =>
                    setState(() => _raw = BanglaKeypad.backspace(_raw)),
                onClear: () => setState(() => _raw = ''),
                onEnter: () => Navigator.of(
                  context,
                ).pop(BanglaFormatters.parseTakaToPaisa(_raw)),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.ink,
                          side: const BorderSide(color: AppColors.border),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: Text(l10n.bakiCancelButton),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: ElevatedButton(
                        key: ValueKey('${widget.keyPrefix}_done'),
                        onPressed: () => Navigator.of(
                          context,
                        ).pop(BanglaFormatters.parseTakaToPaisa(_raw)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.maroon,
                          foregroundColor: AppColors.goldLight,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: Text(
                          l10n.writeSaveChangesButton,
                          style: AppTheme.uiText(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.goldLight,
                          ),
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

class _OpeningBalancesEditSheet extends ConsumerStatefulWidget {
  const _OpeningBalancesEditSheet({required this.currentProfile});

  final UserLedgerProfile currentProfile;

  @override
  ConsumerState<_OpeningBalancesEditSheet> createState() =>
      _OpeningBalancesEditSheetState();
}

class _OpeningBalancesEditSheetState
    extends ConsumerState<_OpeningBalancesEditSheet> {
  late int _cashPaisa;
  late int _bkashPaisa;
  late int _cardPaisa;
  late String _openingDate;
  String? _dateError;

  @override
  void initState() {
    super.initState();
    _cashPaisa = widget.currentProfile.openingCashPaisa;
    _bkashPaisa = widget.currentProfile.openingBkashPaisa;
    _cardPaisa = widget.currentProfile.openingCardPaisa;
    _openingDate = widget.currentProfile.openingDate;
  }

  Future<void> _pickOpeningDate(AppLocalizations l10n) async {
    final todayKey = ref.read(todayDateKeyProvider);
    final todayDt = DateKey.parse(todayKey);
    final firstDt = DateTime(todayDt.year - 10, 1, 1);
    final currentKey = _openingDate.isNotEmpty ? _openingDate : todayKey;
    final rawInit = DateKey.parse(currentKey);
    final initialDt = rawInit.isAfter(todayDt)
        ? todayDt
        : (rawInit.isBefore(firstDt) ? firstDt : rawInit);

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDt,
      firstDate: firstDt,
      lastDate: todayDt,
    );
    if (picked == null || !mounted) return;
    final pickedKey = DateKey.fromDateTime(picked);

    final user = ref.read(currentUserProvider);
    if (user != null) {
      final earliest = await ref
          .read(ledgerRepositoryProvider)
          .getEarliestEntryDate(user.uid);
      if (!mounted) return;
      if (earliest != null && pickedKey.compareTo(earliest) > 0) {
        setState(() => _dateError = l10n.errorOpeningDateAfterEntries);
        return;
      }
    }

    setState(() {
      _openingDate = pickedKey;
      _dateError = null;
    });
  }

  Future<void> _editRow({
    required String label,
    required int currentValue,
    required String keyPrefix,
    required ValueChanged<int> onUpdated,
  }) async {
    final result = await showBanglaAmountKeypadSheet(
      context,
      title: label,
      initialPaisa: currentValue,
      keyPrefix: keyPrefix,
    );
    if (result != null && mounted) {
      setState(() => onUpdated(result));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isBangla = Localizations.localeOf(context).languageCode == 'bn';

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 20),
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
                l10n.openingEditTitle,
                style: AppTheme.ledgerText(
                  fontSize: 22,
                  color: AppColors.maroon,
                ),
              ),
              const SizedBox(height: 12),

              // Three tappable rows (হাতে নগদ, বিকাশ, কার্ড)
              Container(
                decoration: BoxDecoration(
                  color: AppColors.paperWhite,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border, width: 1),
                ),
                child: Column(
                  children: [
                    _OpeningAmountRow(
                      key: const ValueKey('opening_edit_cash_row'),
                      icon: Icons.payments_outlined,
                      label: l10n.sourceCash,
                      amountText: BanglaFormatters.formatPaisa(
                        _cashPaisa,
                        withSymbol: true,
                        bangla: isBangla,
                      ),
                      onTap: () => _editRow(
                        label: l10n.sourceCash,
                        currentValue: _cashPaisa,
                        keyPrefix: 'opening_cash_kp',
                        onUpdated: (v) => _cashPaisa = v,
                      ),
                    ),
                    const Divider(
                      height: 1,
                      thickness: 1,
                      color: AppColors.ruleTan,
                    ),
                    _OpeningAmountRow(
                      key: const ValueKey('opening_edit_bkash_row'),
                      icon: Icons.phone_android_outlined,
                      label: l10n.sourceBkash,
                      amountText: BanglaFormatters.formatPaisa(
                        _bkashPaisa,
                        withSymbol: true,
                        bangla: isBangla,
                      ),
                      onTap: () => _editRow(
                        label: l10n.sourceBkash,
                        currentValue: _bkashPaisa,
                        keyPrefix: 'opening_bkash_kp',
                        onUpdated: (v) => _bkashPaisa = v,
                      ),
                    ),
                    const Divider(
                      height: 1,
                      thickness: 1,
                      color: AppColors.ruleTan,
                    ),
                    _OpeningAmountRow(
                      key: const ValueKey('opening_edit_card_row'),
                      icon: Icons.credit_card_outlined,
                      label: l10n.sourceCard,
                      amountText: BanglaFormatters.formatPaisa(
                        _cardPaisa,
                        withSymbol: true,
                        bangla: isBangla,
                      ),
                      onTap: () => _editRow(
                        label: l10n.sourceCard,
                        currentValue: _cardPaisa,
                        keyPrefix: 'opening_card_kp',
                        onUpdated: (v) => _cardPaisa = v,
                      ),
                    ),
                    const Divider(
                      height: 1,
                      thickness: 1,
                      color: AppColors.ruleTan,
                    ),
                    _OpeningAmountRow(
                      key: const ValueKey('opening_edit_date_row'),
                      icon: Icons.calendar_today_outlined,
                      label: l10n.openingDateLabel,
                      amountText: BanglaFormatters.formatDayMonth(
                        _openingDate.isNotEmpty
                            ? _openingDate
                            : ref.watch(todayDateKeyProvider),
                        bangla: isBangla,
                      ),
                      onTap: () => _pickOpeningDate(l10n),
                    ),
                  ],
                ),
              ),
              if (_dateError != null) ...[
                const SizedBox(height: 10),
                Text(
                  _dateError!,
                  key: const ValueKey('opening_edit_date_error'),
                  style: AppTheme.uiText(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.khoroch,
                  ),
                ),
              ],
              const SizedBox(height: 12),

              // Warning banner
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.paperCard,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.marginRed, width: 1),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline,
                      size: 18,
                      color: AppColors.khoroch,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.openingEditWarning,
                        style: AppTheme.uiText(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          color: AppColors.khoroch,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 50),
                child: ElevatedButton(
                  key: const ValueKey('opening_edit_save_btn'),
                  onPressed: () async {
                    final user = ref.read(currentUserProvider);
                    if (user == null) return;
                    final repo = ref.read(ledgerRepositoryProvider);
                    if (_openingDate.isNotEmpty &&
                        _openingDate != widget.currentProfile.openingDate) {
                      try {
                        await repo.updateOpeningDate(user.uid, _openingDate);
                      } on OpeningDateViolationException {
                        if (mounted) {
                          setState(
                            () => _dateError = l10n.errorOpeningDateAfterEntries,
                          );
                        }
                        return;
                      }
                    }
                    repo.updateOpeningBalances(
                      user.uid,
                      cashPaisa: _cashPaisa,
                      bkashPaisa: _bkashPaisa,
                      cardPaisa: _cardPaisa,
                    );
                    if (!context.mounted) return;
                    Navigator.of(context).pop();
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(content: Text(l10n.openingEditSaved)),
                      );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.maroon,
                    foregroundColor: AppColors.goldLight,
                    elevation: 0,
                    shadowColor: Colors.transparent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    l10n.writeSaveChangesButton,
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
    );
  }
}

class _OpeningAmountRow extends StatelessWidget {
  const _OpeningAmountRow({
    super.key,
    required this.icon,
    required this.label,
    required this.amountText,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String amountText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 54),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Icon(icon, size: 20, color: AppColors.muted),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.uiText(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 148),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    amountText,
                    style: AppTheme.ledgerText(
                      fontSize: 19,
                      color: AppColors.ink,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              const Icon(
                Icons.edit_outlined,
                size: 16,
                color: AppColors.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/bangla_formatters.dart';
import '../../../core/utils/date_key.dart';
import '../../../core/widgets/ledger_animations.dart';
import '../../../core/widgets/maroon_header.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../ledger/domain/ledger_models.dart';
import '../../ledger/presentation/ledger_providers.dart';
import '../domain/milan_models.dart';
import 'milan_providers.dart';

class MilanScreen extends ConsumerStatefulWidget {
  const MilanScreen({super.key});

  static const double _noteColWidth = 102;
  static const double _totalColWidth = 84;

  @override
  ConsumerState<MilanScreen> createState() => _MilanScreenState();
}

class _MilanScreenState extends ConsumerState<MilanScreen> {
  int _sealDropRunId = 0;
  String? _editedDateKey;

  void _stepNote({
    required String todayKey,
    required Map<int, int> effectiveCounts,
    required int denomTaka,
    required bool increment,
  }) {
    final notifier = ref.read(milanNoteCountsProvider.notifier);
    if (_editedDateKey != todayKey) {
      notifier.loadCounts(effectiveCounts);
      _editedDateKey = todayKey;
    }
    if (increment) {
      notifier.increment(denomTaka);
    } else {
      notifier.decrement(denomTaka);
    }
  }

  void _recordAdjustment(
    BuildContext context, {
    required EntryType type,
    required int amountPaisa,
    required String description,
    required MilanCalculation calc,
    required ReconciliationRecord? existingRec,
  }) {
    final user = ref.read(currentUserProvider);
    if (user == null || amountPaisa <= 0 || existingRec?.sealed == true) return;

    final today = ref.read(todayDateKeyProvider);
    _editedDateKey = today;
    final now = ref.read(clockProvider)();
    final saved = ref.read(ledgerRepositoryProvider).addEntry(
      user.uid,
      LedgerEntry(
        id: '',
        type: type,
        amountPaisa: amountPaisa,
        description: description,
        category: null,
        source: PaymentSource.cash,
        date: today,
        monthKey: DateKey.monthOf(today),
        createdAt: now,
      ),
    );
    ref.read(lastCreatedEntryIdProvider.notifier).markCreated(saved.id);

    // Record adjustmentPaisa on today's reconciliation document (C2):
    // negative for অজানা খরচ, positive for অজানা জমা.
    final signedAdjustment =
        type == EntryType.khoroch ? -amountPaisa : amountPaisa;
    final updatedBookPaisa =
        type == EntryType.khoroch
            ? calc.bookCashPaisa - amountPaisa
            : calc.bookCashPaisa + amountPaisa;

    ref.read(milanRepositoryProvider).saveReconciliation(
      user.uid,
      ReconciliationRecord(
        date: today,
        monthKey: DateKey.monthOf(today),
        bookPaisa: updatedBookPaisa,
        countedPaisa: calc.countedCashPaisa,
        noteCounts: calc.noteCounts,
        sealed: existingRec?.sealed ?? false,
        adjustmentPaisa: (existingRec?.adjustmentPaisa ?? 0) + signedAdjustment,
        createdAt: now,
      ),
    );
  }

  void _stampSeal(
    BuildContext context,
    MilanCalculation calc,
    ReconciliationRecord? existingRec,
  ) {
    final user = ref.read(currentUserProvider);
    final today = ref.read(todayDateKeyProvider);
    if (user == null ||
        !MilanCalculator.canStampSeal(
          targetDateKey: today,
          todayKey: today,
          isMatched: calc.isMatched,
          existingRecord: existingRec,
        )) {
      return;
    }
    final record = ReconciliationRecord(
      date: today,
      monthKey: DateKey.monthOf(today),
      bookPaisa: calc.bookCashPaisa,
      countedPaisa: calc.countedCashPaisa,
      noteCounts: calc.noteCounts,
      sealed: true,
      adjustmentPaisa: existingRec?.adjustmentPaisa ?? 0,
      createdAt: ref.read(clockProvider)(),
    );

    ref.read(milanRepositoryProvider).saveReconciliation(user.uid, record);
    HapticFeedback.heavyImpact();
    setState(() => _sealDropRunId++);

    final l10n = AppLocalizations.of(context);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(l10n.milanSealDoneMessage)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isBangla = Localizations.localeOf(context).languageCode == 'bn';
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final todayKey = ref.watch(todayDateKeyProvider);
    final monthKey = DateKey.monthOf(todayKey);
    final monthYear = BanglaFormatters.formatMonthYear(
      monthKey,
      bangla: isBangla,
    );

    final bookCashAsync = ref.watch(bookCashPaisaProvider);
    final noteCounts = ref.watch(milanNoteCountsProvider);
    final existingRec = ref.watch(todayReconciliationProvider).valueOrNull;
    final streak = ref.watch(milanSealStreakProvider);

    return Scaffold(
      backgroundColor: AppColors.paper,
      body: Column(
        children: [
          MaroonHeader(
            title: l10n.milanTitle,
            subtitle: l10n.milanSubtitle(monthYear),
          ),
          Expanded(
            child: bookCashAsync.when(
              loading: () => const Center(
                child: CircularProgressIndicator(color: AppColors.maroon),
              ),
              error: (_, _) => Center(
                child: Text(
                  l10n.genericError,
                  style: AppTheme.uiText(color: AppColors.khoroch),
                ),
              ),
              data: (bookCashPaisa) {
                final isAlreadySealed = existingRec?.sealed == true;
                final effectiveCounts = isAlreadySealed
                    ? existingRec!.noteCounts
                    : (_editedDateKey == todayKey
                          ? noteCounts
                          : (existingRec?.noteCounts ?? noteCounts));

                final calc = MilanCalculator.compute(
                  bookCashPaisa: bookCashPaisa,
                  noteCounts: effectiveCounts,
                );
                final isSealedNow = isAlreadySealed;

                final countedColor = (calc.isMatched || isSealedNow)
                    ? AppColors.joma
                    : AppColors.khoroch;

                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  children: [
                    // 1. Comparison cards: খাতায় আছে vs আপনি গুনলেন
                    Row(
                      children: [
                        Expanded(
                          child: _ComparisonCard(
                            label: l10n.milanBookCashLabel,
                            amount: BanglaFormatters.formatPaisa(
                              calc.bookCashPaisa,
                              withSymbol: true,
                              bangla: isBangla,
                            ),
                            amountColor: AppColors.ink,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _ComparisonCard(
                            label: l10n.milanCountedCashLabel,
                            amount: BanglaFormatters.formatPaisa(
                              calc.countedCashPaisa,
                              withSymbol: true,
                              bangla: isBangla,
                            ),
                            amountColor: countedColor,
                          ),
                        ),
                      ],
                    ),

                    // Consecutive seal streak banner (C2) — hidden when 0.
                    if (streak > 0) ...[
                      const SizedBox(height: 8),
                      Text(
                        l10n.milanStreakBanner(
                          BanglaFormatters.formatInt(streak, bangla: isBangla),
                        ),
                        key: const ValueKey('milan_streak_text'),
                        textAlign: TextAlign.center,
                        style: AppTheme.uiText(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.joma,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),

                    // 2. Denomination counter ledger table (custom widgets, no DataTable)
                    Container(
                      decoration: BoxDecoration(
                        color: AppColors.paperWhite,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.border, width: 1),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(11),
                        child: Column(
                          children: [
                            // Header row
                            _MilanTableRow(
                              height: 36,
                              backgroundColor: AppColors.paperWhite,
                              showBottomTanRule: false,
                              left: Text(
                                l10n.milanColNote,
                                style: AppTheme.uiText(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.muted,
                                ),
                              ),
                              center: Text(
                                l10n.milanColCount,
                                textAlign: TextAlign.center,
                                style: AppTheme.uiText(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.muted,
                                ),
                              ),
                              right: Text(
                                l10n.milanColTotal,
                                textAlign: TextAlign.right,
                                style: AppTheme.uiText(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.muted,
                                ),
                              ),
                            ),
                            Container(height: 1.5, color: AppColors.marginRed),

                            // Denomination rows
                            for (var i = 0;
                                i < kMilanDenominationsTaka.length;
                                i++)
                              _DenominationRow(
                                denomTaka: kMilanDenominationsTaka[i],
                                count:
                                    calc.noteCounts[kMilanDenominationsTaka[i]] ??
                                    0,
                                lineTotalPaisa: calc.lineTotalPaisa(
                                  kMilanDenominationsTaka[i],
                                ),
                                isBangla: isBangla,
                                showBottomTanRule:
                                    i < kMilanDenominationsTaka.length - 1,
                                decreaseTooltip: l10n.decreaseNoteTooltip,
                                increaseTooltip: l10n.increaseNoteTooltip,
                                locked: isAlreadySealed,
                                onDecrement: () => _stepNote(
                                  todayKey: todayKey,
                                  effectiveCounts: effectiveCounts,
                                  denomTaka: kMilanDenominationsTaka[i],
                                  increment: false,
                                ),
                                onIncrement: () => _stepNote(
                                  todayKey: todayKey,
                                  effectiveCounts: effectiveCounts,
                                  denomTaka: kMilanDenominationsTaka[i],
                                  increment: true,
                                ),
                              ),

                            // Double red rule before totals footer
                            const Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  height: 1,
                                  width: double.infinity,
                                  child: ColoredBox(color: AppColors.marginRed),
                                ),
                                SizedBox(
                                  height: 2,
                                  width: double.infinity,
                                  child: ColoredBox(
                                    color: AppColors.paperWhite,
                                  ),
                                ),
                                SizedBox(
                                  height: 1,
                                  width: double.infinity,
                                  child: ColoredBox(color: AppColors.marginRed),
                                ),
                              ],
                            ),

                            // Footer row: মোট গুনলাম | ১৫টি নোট | ২,৮০০
                            _MilanTableRow(
                              height: 44,
                              backgroundColor: AppColors.paperDark,
                              showBottomTanRule: false,
                              left: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  l10n.milanTotalCounted,
                                  maxLines: 1,
                                  style: AppTheme.uiText(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.ink,
                                  ),
                                ),
                              ),
                              center: Text(
                                l10n.milanNotesCount(
                                  BanglaFormatters.formatInt(
                                    calc.totalNotes,
                                    bangla: isBangla,
                                  ),
                                ),
                                textAlign: TextAlign.center,
                                style: AppTheme.uiText(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.muted,
                                ),
                              ),
                              right: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: Text(
                                  BanglaFormatters.formatPaisa(
                                    calc.countedCashPaisa,
                                    bangla: isBangla,
                                  ),
                                  textAlign: TextAlign.right,
                                  style: AppTheme.ledgerText(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                    color: countedColor,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // 3. Reconciliation status, seal badge, and action CTA card
                    _MilanStatusCard(
                      calc: calc,
                      isBangla: isBangla,
                      isSealed: isSealedNow,
                      sealDropRunId: _sealDropRunId,
                      disableAnimations: disableAnimations,
                      onRecordUnknownExpense: () => _recordAdjustment(
                        context,
                        type: EntryType.khoroch,
                        amountPaisa: calc.shortfallPaisa,
                        description: l10n.milanUnknownExpenseDesc,
                        calc: calc,
                        existingRec: existingRec,
                      ),
                      onRecordUnknownIncome: () => _recordAdjustment(
                        context,
                        type: EntryType.joma,
                        amountPaisa: calc.surplusPaisa,
                        description: l10n.milanUnknownIncomeDesc,
                        calc: calc,
                        existingRec: existingRec,
                      ),
                      onStampSeal: () => _stampSeal(context, calc, existingRec),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ComparisonCard extends StatelessWidget {
  const _ComparisonCard({
    required this.label,
    required this.amount,
    required this.amountColor,
  });

  final String label;
  final String amount;
  final Color amountColor;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: '$label, $amount',
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(
        color: AppColors.paperCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.uiText(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              amount,
              style: AppTheme.ledgerText(
                fontSize: 26,
                fontWeight: FontWeight.w400,
                color: amountColor,
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }
}

class _DenominationRow extends StatelessWidget {
  const _DenominationRow({
    required this.denomTaka,
    required this.count,
    required this.lineTotalPaisa,
    required this.isBangla,
    required this.showBottomTanRule,
    required this.decreaseTooltip,
    required this.increaseTooltip,
    required this.locked,
    required this.onDecrement,
    required this.onIncrement,
  });

  final int denomTaka;
  final int count;
  final int lineTotalPaisa;
  final bool isBangla;
  final bool showBottomTanRule;
  final String decreaseTooltip;
  final String increaseTooltip;
  final bool locked;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;

  @override
  Widget build(BuildContext context) {
    return _MilanTableRow(
      height: 54,
      backgroundColor: AppColors.paperWhite,
      showBottomTanRule: showBottomTanRule,
      left: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          BanglaFormatters.formatPaisa(
            denomTaka * 100,
            withSymbol: true,
            bangla: isBangla,
          ),
          style: AppTheme.ledgerText(fontSize: 16.5, color: AppColors.ink),
        ),
      ),
      center: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          _StepperButton(
            key: ValueKey('milan_dec_$denomTaka'),
            icon: Icons.remove,
            tooltip: decreaseTooltip,
            enabled: !locked && count > 0,
            onTap: onDecrement,
          ),
          SizedBox(
            width: 30,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                BanglaFormatters.formatInt(count, bangla: isBangla),
                key: ValueKey('milan_count_$denomTaka'),
                textAlign: TextAlign.center,
                style: AppTheme.ledgerText(fontSize: 17, color: AppColors.ink),
              ),
            ),
          ),
          _StepperButton(
            key: ValueKey('milan_inc_$denomTaka'),
            icon: Icons.add,
            tooltip: increaseTooltip,
            enabled: !locked,
            onTap: onIncrement,
          ),
        ],
      ),
      right: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerRight,
        child: Text(
          BanglaFormatters.formatPaisa(lineTotalPaisa, bangla: isBangla),
          textAlign: TextAlign.right,
          style: AppTheme.ledgerText(fontSize: 16.5, color: AppColors.ink),
        ),
      ),
    );
  }
}

class _StepperButton extends StatelessWidget {
  const _StepperButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled,
      label: tooltip,
      child: Material(
        color: AppColors.paperDark,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.border, width: 1),
            ),
            child: Icon(
              icon,
              size: 19,
              color: enabled
                  ? AppColors.ink
                  : AppColors.muted.withValues(alpha: 0.4),
            ),
          ),
        ),
      ),
    );
  }
}

class _MilanTableRow extends StatelessWidget {
  const _MilanTableRow({
    required this.height,
    required this.backgroundColor,
    required this.left,
    required this.center,
    required this.right,
    required this.showBottomTanRule,
  });

  final double height;
  final Color backgroundColor;
  final Widget left;
  final Widget center;
  final Widget right;
  final bool showBottomTanRule;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(minHeight: height),
      decoration: BoxDecoration(
        color: backgroundColor,
        border: showBottomTanRule
            ? const Border(
                bottom: BorderSide(color: AppColors.ruleTan, width: 1),
              )
            : null,
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: MilanScreen._noteColWidth,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 4, 6, 4),
                child: Align(alignment: Alignment.centerLeft, child: left),
              ),
            ),
            const SizedBox(
              width: 1,
              child: ColoredBox(color: AppColors.marginRed),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Center(child: center),
              ),
            ),
            const SizedBox(
              width: 1,
              child: ColoredBox(color: AppColors.marginRed),
            ),
            SizedBox(
              width: MilanScreen._totalColWidth,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 4, 10, 4),
                child: Align(alignment: Alignment.centerRight, child: right),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MilanStatusCard extends StatelessWidget {
  const _MilanStatusCard({
    required this.calc,
    required this.isBangla,
    required this.isSealed,
    required this.sealDropRunId,
    required this.disableAnimations,
    required this.onRecordUnknownExpense,
    required this.onRecordUnknownIncome,
    required this.onStampSeal,
  });

  final MilanCalculation calc;
  final bool isBangla;
  final bool isSealed;
  final int sealDropRunId;
  final bool disableAnimations;
  final VoidCallback onRecordUnknownExpense;
  final VoidCallback onRecordUnknownIncome;
  final VoidCallback onStampSeal;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    final Color borderColor;
    final Color titleColor;
    final String title;
    final String subtitle;
    final String buttonText;
    final Color buttonBg;
    final Color buttonFg;
    final VoidCallback? onPressed;

    if (isSealed) {
      borderColor = AppColors.joma;
      titleColor = AppColors.joma;
      title = l10n.milanMatchedTitle;
      subtitle = l10n.milanMatchedSubtitle;
      buttonText = l10n.milanSealedButton;
      buttonBg = AppColors.joma;
      buttonFg = AppColors.paperWhite;
      onPressed = null;
    } else if (calc.isShortfall) {
      final diffStr = BanglaFormatters.formatPaisa(
        calc.shortfallPaisa,
        bangla: isBangla,
      );
      borderColor = AppColors.marginRed;
      titleColor = AppColors.khoroch;
      title = l10n.milanShortfallTitle(diffStr);
      subtitle = l10n.milanShortfallSubtitle;
      buttonText = l10n.milanShortfallButton;
      buttonBg = AppColors.maroon;
      buttonFg = AppColors.goldLight;
      onPressed = onRecordUnknownExpense;
    } else if (calc.isSurplus) {
      final diffStr = BanglaFormatters.formatPaisa(
        calc.surplusPaisa,
        bangla: isBangla,
      );
      borderColor = AppColors.marginRed;
      titleColor = AppColors.ink;
      title = l10n.milanSurplusTitle(diffStr);
      subtitle = l10n.milanSurplusSubtitle;
      buttonText = l10n.milanSurplusButton;
      buttonBg = AppColors.maroon;
      buttonFg = AppColors.goldLight;
      onPressed = onRecordUnknownIncome;
    } else {
      borderColor = AppColors.joma;
      titleColor = AppColors.joma;
      title = l10n.milanMatchedTitle;
      subtitle = l10n.milanMatchedSubtitle;
      buttonText = isSealed ? l10n.milanSealedButton : l10n.milanSealButton;
      buttonBg = AppColors.joma;
      buttonFg = AppColors.paperWhite;
      onPressed = isSealed ? null : onStampSeal;
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.paperWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppTheme.ledgerText(
                        fontSize: 20,
                        fontWeight: FontWeight.w400,
                        color: titleColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: AppTheme.uiText(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w400,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              _SealStampWidget(
                matched: calc.isMatched || isSealed,
                sealed: isSealed,
                animateDrop: !disableAnimations && sealDropRunId > 0,
                dropRunId: sealDropRunId,
                placeholderText: l10n.milanSealPlaceholder,
                matchedText: l10n.milanSealMatched,
              ),
            ],
          ),
          const SizedBox(height: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: ElevatedButton(
              onPressed: onPressed,
              style: ElevatedButton.styleFrom(
                backgroundColor: buttonBg,
                foregroundColor: buttonFg,
                disabledBackgroundColor: AppColors.joma.withValues(alpha: 0.25),
                disabledForegroundColor: AppColors.joma,
                elevation: 0,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                buttonText,
                textAlign: TextAlign.center,
                style: AppTheme.uiText(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: onPressed == null ? AppColors.joma : buttonFg,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SealStampWidget extends StatelessWidget {
  const _SealStampWidget({
    required this.matched,
    required this.sealed,
    required this.animateDrop,
    required this.dropRunId,
    required this.placeholderText,
    required this.matchedText,
  });

  final bool matched;
  final bool sealed;
  final bool animateDrop;
  final int dropRunId;
  final String placeholderText;
  final String matchedText;

  @override
  Widget build(BuildContext context) {
    if (sealed) {
      final stamp = Transform.rotate(
        angle: -0.14,
        child: Container(
          key: const ValueKey('milan_seal_stamped'),
          width: 68,
          height: 68,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.joma.withValues(alpha: 0.10),
            border: Border.all(color: AppColors.joma, width: 2),
          ),
          padding: const EdgeInsets.all(3),
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: AppColors.joma.withValues(alpha: 0.75),
                width: 1,
              ),
            ),
            alignment: Alignment.center,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.verified, size: 16, color: AppColors.joma),
                Text(
                  matchedText,
                  textAlign: TextAlign.center,
                  style: AppTheme.uiText(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.joma,
                    height: 1.15,
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      if (!animateDrop) return stamp;

      return TweenAnimationBuilder<double>(
        key: ValueKey('seal_drop_$dropRunId'),
        tween: Tween(begin: 0.0, end: 1.0),
        duration: LedgerAnimationMath.sealDropDuration,
        curve: Curves.easeOut,
        builder: (context, t, child) {
          final xform = LedgerAnimationMath.sealDropTransform(t);
          return Transform.rotate(
            angle: xform.extraAngleRadians,
            child: Transform.scale(scale: xform.scale, child: child),
          );
        },
        child: stamp,
      );
    }

    return SizedBox(
      width: 66,
      height: 66,
      child: CustomPaint(
        painter: _DashedCirclePainter(
          color: matched ? AppColors.joma : AppColors.muted.withValues(alpha: 0.65),
        ),
        child: Center(
          child: Text(
            placeholderText,
            textAlign: TextAlign.center,
            style: AppTheme.uiText(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: matched ? AppColors.joma : AppColors.muted,
              height: 1.25,
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedCirclePainter extends CustomPainter {
  const _DashedCirclePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;

    final radius = (math.min(size.width, size.height) / 2) - 1;
    final rect = Rect.fromCircle(
      center: Offset(size.width / 2, size.height / 2),
      radius: radius,
    );

    const dashCount = 24;
    const step = (2 * math.pi) / dashCount;
    const sweep = step * 0.52;
    for (var i = 0; i < dashCount; i++) {
      canvas.drawArc(rect, i * step, sweep, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _DashedCirclePainter oldDelegate) =>
      oldDelegate.color != color;
}

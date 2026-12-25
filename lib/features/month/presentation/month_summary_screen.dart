import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/bangla_formatters.dart';
import '../../../core/utils/date_key.dart';
import '../../../core/widgets/ledger_table.dart';
import '../../../core/widgets/maroon_header.dart';
import '../../../core/widgets/paper_scaffold.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../ledger/domain/ledger_models.dart';
import '../../ledger/presentation/ledger_providers.dart';
import '../../milan/domain/milan_models.dart';
import '../../milan/presentation/milan_providers.dart';

/// Full-screen monthly volume summary (`খণ্ডের যোগফল`, route `/month/:yyyy-mm`),
/// with no bottom navigation bar.
class MonthSummaryScreen extends ConsumerWidget {
  const MonthSummaryScreen({super.key, required this.monthKey});

  final String monthKey;

  String _earliestNavigableMonth({
    required String currentMonthKey,
    required List<MonthSummary> summaries,
    required UserLedgerProfile? profile,
  }) {
    var earliest = currentMonthKey;
    for (final s in summaries) {
      if (s.entryCount > 0 && s.monthKey.compareTo(earliest) < 0) {
        earliest = s.monthKey;
      }
    }
    if (profile != null && profile.openingDate.length >= 7) {
      final openMonth = DateKey.monthOf(profile.openingDate);
      if (openMonth.compareTo(earliest) < 0) {
        earliest = openMonth;
      }
    }
    return earliest;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isBangla = Localizations.localeOf(context).languageCode == 'bn';

    final todayKey = ref.watch(todayDateKeyProvider);
    final currentMonthKey = DateKey.monthOf(todayKey);
    final summaries = ref.watch(monthSummariesProvider).valueOrNull ?? const [];
    final profile = ref.watch(userProfileProvider).valueOrNull;

    final earliestMonth = _earliestNavigableMonth(
      currentMonthKey: currentMonthKey,
      summaries: summaries,
      profile: profile,
    );

    final effectiveMonth = monthKey.compareTo(currentMonthKey) > 0
        ? currentMonthKey
        : monthKey;

    final canGoPrev = effectiveMonth.compareTo(earliestMonth) > 0;
    final canGoNext = effectiveMonth.compareTo(currentMonthKey) < 0;

    final reportAsync = ref.watch(monthReportProvider(effectiveMonth));
    final sealSummary = ref.watch(monthSealSummaryProvider(effectiveMonth));
    final subtitle = BanglaFormatters.formatMonthYear(
      effectiveMonth,
      bangla: isBangla,
    );

    return PaperScaffold(
      header: KhataHeader(
        title: l10n.monthSummaryTitle,
        subtitle: subtitle,
        leading: SizedBox(
          width: 44,
          height: 44,
          child: IconButton(
            key: const ValueKey('month_back_btn'),
            onPressed: () {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go('/cover');
              }
            },
            tooltip: l10n.backTooltip,
            icon: const Icon(
              Icons.chevron_left,
              color: AppColors.gold,
              size: 28,
            ),
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _HeaderStepButton(
              key: const ValueKey('month_prev_btn'),
              icon: Icons.chevron_left,
              tooltip: l10n.monthSummaryPrevTooltip,
              enabled: canGoPrev,
              onTap: () {
                final prev = DateKey.shiftMonths(effectiveMonth, -1);
                context.replace('/month/$prev');
              },
            ),
            const SizedBox(width: 4),
            _HeaderStepButton(
              key: const ValueKey('month_next_btn'),
              icon: Icons.chevron_right,
              tooltip: l10n.monthSummaryNextTooltip,
              enabled: canGoNext,
              onTap: () {
                final next = DateKey.shiftMonths(effectiveMonth, 1);
                context.replace('/month/$next');
              },
            ),
          ],
        ),
      ),
      body: reportAsync.when(
        loading: () => const Center(
          child: CircularProgressIndicator(color: AppColors.maroon),
        ),
        error: (_, _) => Center(
          child: Text(
            l10n.genericError,
            style: AppTheme.uiText(color: AppColors.khoroch),
          ),
        ),
        data: (report) => _MonthReportBody(
          report: report,
          sealSummary: sealSummary,
          todayKey: todayKey,
          isBangla: isBangla,
          onOpenDayPage: (dateKey) => context.go('/page/$dateKey'),
          onOpenFirstPage: () {
            final firstDay = DateKey.firstDayOfMonth(effectiveMonth);
            context.go('/page/$firstDay');
          },
        ),
      ),
    );
  }
}

class _HeaderStepButton extends StatelessWidget {
  const _HeaderStepButton({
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
    return SizedBox(
      width: 44,
      height: 44,
      child: IconButton(
        onPressed: enabled ? onTap : null,
        tooltip: tooltip,
        style: IconButton.styleFrom(
          backgroundColor: AppColors.maroonDark.withValues(alpha: 0.6),
          side: BorderSide(
            color: enabled
                ? AppColors.gold
                : AppColors.gold.withValues(alpha: 0.28),
            width: 1,
          ),
        ),
        icon: Icon(
          icon,
          size: 22,
          color: enabled
              ? AppColors.gold
              : AppColors.gold.withValues(alpha: 0.3),
        ),
      ),
    );
  }
}

class _MonthReportBody extends StatelessWidget {
  const _MonthReportBody({
    required this.report,
    required this.sealSummary,
    required this.todayKey,
    required this.isBangla,
    required this.onOpenDayPage,
    required this.onOpenFirstPage,
  });

  final MonthReport report;
  final MonthSealSummary sealSummary;
  final String todayKey;
  final bool isBangla;
  final ValueChanged<String> onOpenDayPage;
  final VoidCallback onOpenFirstPage;

  Widget _amountCell(
    int paisa,
    Color color, {
    bool bold = false,
    bool withSymbol = false,
  }) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerRight,
      child: Text(
        BanglaFormatters.formatPaisa(
          paisa,
          withSymbol: withSymbol,
          bangla: isBangla,
        ),
        textAlign: TextAlign.right,
        maxLines: 1,
        style: AppTheme.ledgerText(
          fontSize: 16,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
          color: color,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    final openingColor = report.openingCarryPaisa < 0
        ? AppColors.khoroch
        : AppColors.ink;
    final closingColor = report.closingCarryPaisa < 0
        ? AppColors.khoroch
        : AppColors.ink;

    final sealedDaysRatio =
        '${BanglaFormatters.formatInt(sealSummary.sealedDaysCount, bangla: isBangla)} / '
        '${BanglaFormatters.formatInt(sealSummary.daysPassed, bangla: isBangla)}';

    return SafeArea(
      top: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      children: [
        // 1. Volume summary table: শুরুর জের, মোট জমা, মোট খরচ, শেষ জের
        LedgerTable(
          columns: [
            LedgerColumnSpec(label: l10n.colDescription, flex: 2),
            LedgerColumnSpec(
              label: l10n.colJoma,
              width: 96,
              alignment: Alignment.centerRight,
              headerColor: AppColors.joma,
            ),
            LedgerColumnSpec(
              label: l10n.colKhoroch,
              width: 90,
              alignment: Alignment.centerRight,
              headerColor: AppColors.khoroch,
            ),
          ],
          rows: [
            LedgerTableRowData(
              cells: [
                Text(
                  l10n.monthSummaryOpeningCarry,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.ledgerText(
                    fontSize: 16,
                    fontStyle: FontStyle.italic,
                    color: AppColors.muted,
                  ),
                ),
                _amountCell(report.openingCarryPaisa, openingColor),
                const SizedBox.shrink(),
              ],
            ),
            LedgerTableRowData(
              cells: [
                Text(
                  l10n.monthSummaryTotalJoma,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.uiText(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
                _amountCell(report.totalJomaPaisa, AppColors.joma, bold: true),
                const SizedBox.shrink(),
              ],
            ),
            LedgerTableRowData(
              cells: [
                Text(
                  l10n.monthSummaryTotalKhoroch,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.uiText(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox.shrink(),
                _amountCell(
                  report.totalKhorochPaisa,
                  AppColors.khoroch,
                  bold: true,
                ),
              ],
            ),
          ],
          totalRow: LedgerTableRowData(
            isTotal: true,
            cells: [
              Text(
                l10n.monthSummaryClosingCarry,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.ledgerText(
                  fontSize: 16,
                  fontStyle: FontStyle.italic,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
              _amountCell(report.closingCarryPaisa, closingColor, bold: true),
              const SizedBox.shrink(),
            ],
          ),
        ),

        if (report.isEmpty) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
            decoration: BoxDecoration(
              color: AppColors.paperWhite,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border, width: 1),
            ),
            child: Text(
              l10n.monthSummaryEmpty,
              textAlign: TextAlign.center,
              style: AppTheme.ledgerText(
                fontSize: 16.5,
                color: AppColors.muted,
              ),
            ),
          ),
        ] else ...[
          // 2. Expense breakdown table: খরচের খাত
          if (report.expenseCategories.isNotEmpty) ...[
            const SizedBox(height: 18),
            _SectionHeading(label: l10n.monthSummaryCategoriesHeading),
            const SizedBox(height: 8),
            LedgerTable(
              columns: [
                LedgerColumnSpec(label: l10n.monthSummaryColCategory, flex: 3),
                LedgerColumnSpec(
                  label: l10n.monthSummaryColCount,
                  width: 56,
                  alignment: Alignment.center,
                ),
                LedgerColumnSpec(
                  label: l10n.monthSummaryColTotal,
                  width: 86,
                  alignment: Alignment.centerRight,
                  headerColor: AppColors.khoroch,
                ),
                LedgerColumnSpec(
                  label: l10n.monthSummaryColShare,
                  width: 56,
                  alignment: Alignment.centerRight,
                ),
              ],
              rows: [
                for (final row in report.expenseCategories)
                  LedgerTableRowData(
                    cells: [
                      Text(
                        row.category.localizedLabel(l10n),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.uiText(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                        ),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          BanglaFormatters.formatInt(
                            row.count,
                            bangla: isBangla,
                          ),
                          style: AppTheme.ledgerText(
                            fontSize: 15,
                            color: AppColors.muted,
                          ),
                        ),
                      ),
                      _amountCell(row.totalPaisa, AppColors.khoroch),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          '${BanglaFormatters.formatInt(row.percent, bangla: isBangla)}%',
                          style: AppTheme.ledgerText(
                            fontSize: 15,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
              totalRow: LedgerTableRowData(
                isTotal: true,
                cells: [
                  Text(
                    l10n.monthSummaryTotalRow,
                    style: AppTheme.uiText(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      BanglaFormatters.formatInt(
                        report.totalExpenseCount,
                        bangla: isBangla,
                      ),
                      style: AppTheme.ledgerText(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  _amountCell(
                    report.totalKhorochPaisa,
                    AppColors.khoroch,
                    bold: true,
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      '${BanglaFormatters.formatInt(100, bangla: isBangla)}%',
                      style: AppTheme.ledgerText(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // 3. Payment source table: কোথায় কত
          const SizedBox(height: 18),
          _SectionHeading(label: l10n.monthSummarySourcesHeading),
          const SizedBox(height: 8),
          LedgerTable(
            columns: [
              LedgerColumnSpec(label: l10n.monthSummaryColSource, flex: 2),
              LedgerColumnSpec(
                label: l10n.colJoma,
                width: 96,
                alignment: Alignment.centerRight,
                headerColor: AppColors.joma,
              ),
              LedgerColumnSpec(
                label: l10n.colKhoroch,
                width: 90,
                alignment: Alignment.centerRight,
                headerColor: AppColors.khoroch,
              ),
            ],
            rows: [
              LedgerTableRowData(
                cells: [
                  Text(
                    l10n.sourceCash,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.uiText(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                  _amountCell(report.cashJomaPaisa, AppColors.joma),
                  _amountCell(report.cashKhorochPaisa, AppColors.khoroch),
                ],
              ),
              LedgerTableRowData(
                cells: [
                  Text(
                    l10n.sourceBkash,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.uiText(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                  _amountCell(report.bkashJomaPaisa, AppColors.joma),
                  _amountCell(report.bkashKhorochPaisa, AppColors.khoroch),
                ],
              ),
              LedgerTableRowData(
                cells: [
                  Text(
                    l10n.sourceCard,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.uiText(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                  _amountCell(report.cardJomaPaisa, AppColors.joma),
                  _amountCell(report.cardKhorochPaisa, AppColors.khoroch),
                ],
              ),
            ],
          ),
        ],

        // 4. C2: সিলের খাতা — হিসাব মিলান table + 28–31 day circles strip
        const SizedBox(height: 18),
        _SectionHeading(label: l10n.monthSummaryMilanHeading),
        const SizedBox(height: 8),
        LedgerTable(
          columns: [
            LedgerColumnSpec(label: l10n.colDescription, flex: 2),
            LedgerColumnSpec(
              label: l10n.monthSummaryColTotal,
              width: 116,
              alignment: Alignment.centerRight,
            ),
          ],
          rows: [
            LedgerTableRowData(
              cells: [
                Text(
                  l10n.monthSummarySealedDays,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.uiText(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    sealedDaysRatio,
                    key: const ValueKey('month_sealed_days_value'),
                    style: AppTheme.ledgerText(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.joma,
                    ),
                  ),
                ),
              ],
            ),
            LedgerTableRowData(
              cells: [
                Text(
                  l10n.monthSummaryUnknownExpense,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.uiText(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
                _amountCell(
                  sealSummary.unknownExpensePaisa,
                  AppColors.khoroch,
                  withSymbol: true,
                ),
              ],
            ),
            LedgerTableRowData(
              cells: [
                Text(
                  l10n.monthSummaryUnknownIncome,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.uiText(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
                _amountCell(
                  sealSummary.unknownIncomePaisa,
                  AppColors.joma,
                  withSymbol: true,
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),
        _MonthSealDayStrip(
          sealSummary: sealSummary,
          todayKey: todayKey,
          isBangla: isBangla,
          onTapDay: onOpenDayPage,
        ),

        const SizedBox(height: 20),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 50),
          child: ElevatedButton(
            key: const ValueKey('month_open_first_page_btn'),
            onPressed: onOpenFirstPage,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.maroon,
              foregroundColor: AppColors.goldLight,
              elevation: 0,
              shadowColor: Colors.transparent,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              l10n.monthSummaryOpenFirstPage,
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
    );
  }
}

/// 28–31 day circles wrapped in rows of 7 (36 dp circle inside >=44 dp tap area).
class _MonthSealDayStrip extends StatelessWidget {
  const _MonthSealDayStrip({
    required this.sealSummary,
    required this.todayKey,
    required this.isBangla,
    required this.onTapDay,
  });

  final MonthSealSummary sealSummary;
  final String todayKey;
  final bool isBangla;
  final ValueChanged<String> onTapDay;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final totalDays = sealSummary.daysInMonth;
    final rowCount = (totalDays + 6) ~/ 7;
    final first = DateKey.parseMonth(sealSummary.monthKey);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.paperWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border, width: 1),
      ),
      child: Column(
        children: [
          for (var row = 0; row < rowCount; row++)
            Row(
              children: [
                for (var col = 0; col < 7; col++)
                  Expanded(
                    child: _buildCell(
                      day: row * 7 + col + 1,
                      totalDays: totalDays,
                      year: first.year,
                      month: first.month,
                      l10n: l10n,
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildCell({
    required int day,
    required int totalDays,
    required int year,
    required int month,
    required AppLocalizations l10n,
  }) {
    if (day > totalDays) {
      return const SizedBox(height: 44);
    }

    final dateKey = DateKey.fromDateTime(DateTime(year, month, day));
    final isSealed = sealSummary.sealedDates.contains(dateKey);
    final isFuture = dateKey.compareTo(todayKey) > 0;
    final dayLabel = BanglaFormatters.formatInt(day, bangla: isBangla);
    final spokenDate = BanglaFormatters.formatDayMonth(
      dateKey,
      bangla: isBangla,
    );
    final semantics = isSealed
        ? l10n.semanticsDaySealed(spokenDate)
        : isFuture
        ? l10n.semanticsDayFuture(spokenDate)
        : l10n.semanticsDayUnsealed(spokenDate);

    final Widget circle;
    if (isSealed) {
      circle = Container(
        key: ValueKey('seal_circle_stamped_$dateKey'),
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.joma,
        ),
        child: const Icon(
          Icons.check,
          size: 18,
          color: AppColors.paperWhite,
        ),
      );
    } else if (isFuture) {
      circle = Container(
        key: ValueKey('seal_circle_future_$dateKey'),
        width: 36,
        height: 36,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.paperCard.withValues(alpha: 0.45),
          border: Border.all(
            color: AppColors.border.withValues(alpha: 0.55),
            width: 1,
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            dayLabel,
            style: AppTheme.ledgerText(
              fontSize: 13.5,
              color: AppColors.muted.withValues(alpha: 0.42),
            ),
          ),
        ),
      );
    } else {
      circle = SizedBox(
        key: ValueKey('seal_circle_missed_$dateKey'),
        width: 36,
        height: 36,
        child: CustomPaint(
          painter: _SealDayDashedCirclePainter(
            color: AppColors.muted.withValues(alpha: 0.65),
          ),
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  dayLabel,
                  style: AppTheme.ledgerText(
                    fontSize: 13.5,
                    color: AppColors.muted,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Semantics(
      button: true,
      label: semantics,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey('seal_day_$dateKey'),
          onTap: () => onTapDay(dateKey),
          borderRadius: BorderRadius.circular(22),
          child: SizedBox(
            height: 44,
            child: Center(child: circle),
          ),
        ),
      ),
    );
  }
}

class _SealDayDashedCirclePainter extends CustomPainter {
  const _SealDayDashedCirclePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3;
    final radius = (math.min(size.width, size.height) / 2) - 1;
    final rect = Rect.fromCircle(
      center: Offset(size.width / 2, size.height / 2),
      radius: radius,
    );
    const dashCount = 14;
    const step = (2 * math.pi) / dashCount;
    const sweep = step * 0.52;
    for (var i = 0; i < dashCount; i++) {
      canvas.drawArc(rect, i * step, sweep, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SealDayDashedCirclePainter old) =>
      old.color != color;
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: AppTheme.ledgerText(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: AppColors.maroon,
      ),
    );
  }
}

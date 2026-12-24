import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/bangla_formatters.dart';
import '../../../core/utils/date_key.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/presentation/auth_providers.dart';
import '../domain/ledger_calculator.dart';
import '../domain/ledger_models.dart';
import 'ledger_providers.dart';

/// Opens the B2 `তারিখে যান` calendar & 12-month entry search bottom sheet.
Future<void> showDateJumpSearchSheet(
  BuildContext context, {
  String? initialDateKey,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.paper,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => DateJumpSearchSheet(initialDateKey: initialDateKey),
  );
}

class DateJumpSearchSheet extends ConsumerStatefulWidget {
  const DateJumpSearchSheet({super.key, this.initialDateKey});

  final String? initialDateKey;

  @override
  ConsumerState<DateJumpSearchSheet> createState() =>
      _DateJumpSearchSheetState();
}

class _DateJumpSearchSheetState extends ConsumerState<DateJumpSearchSheet> {
  final _searchCtrl = TextEditingController();
  late String _displayedMonthKey;
  String _query = '';

  @override
  void initState() {
    super.initState();
    final baseDate =
        widget.initialDateKey ?? ref.read<String>(todayDateKeyProvider);
    _displayedMonthKey = DateKey.monthOf(baseDate);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _openDate(BuildContext context, String dateKey) {
    Navigator.of(context).pop();
    context.go('/page/$dateKey');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isBangla = Localizations.localeOf(context).languageCode == 'bn';

    final todayKey = ref.watch(todayDateKeyProvider);
    final tomorrowKey = DateKey.shiftDays(todayKey, 1);
    final currentMonthKey = DateKey.monthOf(todayKey);
    final maxMonthKey = DateKey.monthOf(tomorrowKey);

    final profile = ref.watch(userProfileProvider).valueOrNull;
    final openingDate = profile?.openingDate ?? '';
    final minMonthKey = openingDate.length >= 7
        ? DateKey.monthOf(openingDate)
        : null;

    // Single date-range query covering the last 12 months for in-memory search.
    final searchStartDate = DateKey.firstDayOfMonth(
      DateKey.shiftMonths(currentMonthKey, -11),
    );
    final rangeAsync = ref.watch(
      entriesRangeProvider((
        startDateKey: searchStartDate,
        endDateKey: tomorrowKey,
      )),
    );

    // Also watch displayed month entries so dots still show if browsing older months.
    final displayedMonthEntries =
        ref.watch(monthEntriesProvider(_displayedMonthKey)).valueOrNull ??
        const <LedgerEntry>[];

    final isSearching = _query.trim().length >= 2;
    final maxSheetHeight = MediaQuery.of(context).size.height * 0.84;

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxSheetHeight),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            10,
            18,
            MediaQuery.of(context).viewInsets.bottom + 16,
          ),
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

              // Title
              Text(
                l10n.dateJumpTitle,
                style: AppTheme.ledgerText(
                  fontSize: 22,
                  color: AppColors.maroon,
                ),
              ),
              const SizedBox(height: 10),

              // Search field
              TextField(
                key: const ValueKey('date_jump_search_field'),
                controller: _searchCtrl,
                onChanged: (v) => setState(() => _query = v),
                textInputAction: TextInputAction.search,
                style: AppTheme.ledgerText(fontSize: 17, color: AppColors.ink),
                decoration: InputDecoration(
                  hintText: l10n.dateJumpSearchHint,
                  hintStyle: AppTheme.uiText(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w400,
                    color: AppColors.muted,
                  ),
                  prefixIcon: const Icon(
                    Icons.search,
                    size: 20,
                    color: AppColors.muted,
                  ),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          key: const ValueKey('date_jump_search_clear'),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _query = '');
                          },
                          icon: const Icon(
                            Icons.close,
                            size: 19,
                            color: AppColors.muted,
                          ),
                        )
                      : null,
                  filled: true,
                  fillColor: AppColors.paperWhite,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(
                      color: AppColors.border,
                      width: 1,
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(
                      color: AppColors.ink,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Either Search Results (>= 2 chars) or Paper Month Calendar
              Flexible(
                child: isSearching
                    ? _SearchResultsList(
                        rangeAsync: rangeAsync,
                        query: _query,
                        isBangla: isBangla,
                        onSelectDate: (d) => _openDate(context, d),
                      )
                    : SingleChildScrollView(
                        child: _PaperMonthCalendar(
                          displayedMonthKey: _displayedMonthKey,
                          todayKey: todayKey,
                          tomorrowKey: tomorrowKey,
                          openingDate: openingDate,
                          selectedDateKey: widget.initialDateKey,
                          datesWithEntries: {
                            for (final e in displayedMonthEntries) e.date,
                          },
                          canGoPrev:
                              minMonthKey == null ||
                              _displayedMonthKey.compareTo(minMonthKey) > 0,
                          canGoNext:
                              _displayedMonthKey.compareTo(maxMonthKey) < 0,
                          isBangla: isBangla,
                          onPrevMonth: () => setState(() {
                            _displayedMonthKey = DateKey.shiftMonths(
                              _displayedMonthKey,
                              -1,
                            );
                          }),
                          onNextMonth: () => setState(() {
                            _displayedMonthKey = DateKey.shiftMonths(
                              _displayedMonthKey,
                              1,
                            );
                          }),
                          onTapToday: () => _openDate(context, todayKey),
                          onSelectDate: (d) => _openDate(context, d),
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

class _PaperMonthCalendar extends StatelessWidget {
  const _PaperMonthCalendar({
    required this.displayedMonthKey,
    required this.todayKey,
    required this.tomorrowKey,
    required this.openingDate,
    required this.selectedDateKey,
    required this.datesWithEntries,
    required this.canGoPrev,
    required this.canGoNext,
    required this.isBangla,
    required this.onPrevMonth,
    required this.onNextMonth,
    required this.onTapToday,
    required this.onSelectDate,
  });

  final String displayedMonthKey;
  final String todayKey;
  final String tomorrowKey;
  final String openingDate;
  final String? selectedDateKey;
  final Set<String> datesWithEntries;
  final bool canGoPrev;
  final bool canGoNext;
  final bool isBangla;
  final VoidCallback onPrevMonth;
  final VoidCallback onNextMonth;
  final VoidCallback onTapToday;
  final ValueChanged<String> onSelectDate;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firstOfMonth = DateKey.parseMonth(displayedMonthKey);
    final totalDays = DateKey.daysInMonth(
      firstOfMonth.year,
      firstOfMonth.month,
    );
    // Sunday = 0 .. Saturday = 6.
    final leadingBlanks = firstOfMonth.weekday % 7;
    final totalCells = ((leadingBlanks + totalDays + 6) ~/ 7) * 7;
    final weekdays = BanglaFormatters.shortWeekdaysSunFirst(bangla: isBangla);

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
      decoration: BoxDecoration(
        color: AppColors.paperWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border, width: 1),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Month bar: ‹  ডিসেম্বর ২০২৬  ›  [আজ]
          Row(
            children: [
              SizedBox(
                width: 44,
                height: 44,
                child: IconButton(
                  key: const ValueKey('calendar_prev_month'),
                  onPressed: canGoPrev ? onPrevMonth : null,
                  tooltip: l10n.dateJumpPrevMonthTooltip,
                  icon: Icon(
                    Icons.chevron_left,
                    color: canGoPrev
                        ? AppColors.ink
                        : AppColors.muted.withValues(alpha: 0.35),
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  BanglaFormatters.formatMonthYear(
                    displayedMonthKey,
                    bangla: isBangla,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.ledgerText(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.maroon,
                  ),
                ),
              ),
              SizedBox(
                width: 44,
                height: 44,
                child: IconButton(
                  key: const ValueKey('calendar_next_month'),
                  onPressed: canGoNext ? onNextMonth : null,
                  tooltip: l10n.dateJumpNextMonthTooltip,
                  icon: Icon(
                    Icons.chevron_right,
                    color: canGoNext
                        ? AppColors.ink
                        : AppColors.muted.withValues(alpha: 0.35),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 44),
                child: OutlinedButton(
                  key: const ValueKey('calendar_today_btn'),
                  onPressed: onTapToday,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.maroon,
                    side: const BorderSide(color: AppColors.maroon, width: 1.1),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: Text(
                    l10n.dateJumpToday,
                    style: AppTheme.uiText(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.maroon,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 12, thickness: 1, color: AppColors.ruleTan),

          // Weekday header row
          Row(
            children: [
              for (final wd in weekdays)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      wd,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.uiText(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.muted,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),

          // Day grid rows
          for (var row = 0; row < totalCells ~/ 7; row++)
            Row(
              children: [
                for (var col = 0; col < 7; col++)
                  Expanded(
                    child: _buildDayCell(
                      dayIndex: row * 7 + col - leadingBlanks + 1,
                      totalDays: totalDays,
                      year: firstOfMonth.year,
                      month: firstOfMonth.month,
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildDayCell({
    required int dayIndex,
    required int totalDays,
    required int year,
    required int month,
  }) {
    if (dayIndex < 1 || dayIndex > totalDays) {
      return const SizedBox(height: 44);
    }

    final dateKey = DateKey.fromDateTime(DateTime(year, month, dayIndex));
    final isAfterTomorrow = dateKey.compareTo(tomorrowKey) > 0;
    final isBeforeOpening =
        openingDate.isNotEmpty && dateKey.compareTo(openingDate) < 0;
    final enabled = !isAfterTomorrow && !isBeforeOpening;
    final isToday = dateKey == todayKey;
    final isSelected = dateKey == selectedDateKey;
    final hasEntries = datesWithEntries.contains(dateKey);

    return SizedBox(
      height: 44,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey('calendar_day_$dateKey'),
          onTap: enabled ? () => onSelectDate(dateKey) : null,
          borderRadius: BorderRadius.circular(22),
          child: Center(
            child: Container(
              width: 38,
              height: 38,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected ? AppColors.paperDark : Colors.transparent,
                border: isToday
                    ? Border.all(color: AppColors.maroon, width: 1.6)
                    : null,
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      BanglaFormatters.formatInt(dayIndex, bangla: isBangla),
                      style: AppTheme.ledgerText(
                        fontSize: 15,
                        fontWeight: isToday ? FontWeight.w700 : FontWeight.w400,
                        color: enabled
                            ? (isToday ? AppColors.maroon : AppColors.ink)
                            : AppColors.muted.withValues(alpha: 0.35),
                      ),
                    ),
                    const SizedBox(height: 1),
                    Container(
                      key: hasEntries
                          ? ValueKey('calendar_dot_$dateKey')
                          : null,
                      width: 4.5,
                      height: 4.5,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: hasEntries && enabled
                            ? AppColors.ink
                            : Colors.transparent,
                      ),
                    ),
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

class _SearchResultsList extends StatelessWidget {
  const _SearchResultsList({
    required this.rangeAsync,
    required this.query,
    required this.isBangla,
    required this.onSelectDate,
  });

  final AsyncValue<List<LedgerEntry>> rangeAsync;
  final String query;
  final bool isBangla;
  final ValueChanged<String> onSelectDate;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return rangeAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 28),
        child: Center(
          child: CircularProgressIndicator(color: AppColors.maroon),
        ),
      ),
      error: (_, _) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Text(
          l10n.genericError,
          textAlign: TextAlign.center,
          style: AppTheme.uiText(color: AppColors.khoroch),
        ),
      ),
      data: (entries) {
        final results = LedgerCalculator.searchEntries(
          entries: entries,
          query: query,
          limit: 50,
        );

        if (results.isEmpty) {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 26),
            decoration: BoxDecoration(
              color: AppColors.paperWhite,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border, width: 1),
            ),
            child: Text(
              l10n.dateJumpNoResults,
              textAlign: TextAlign.center,
              style: AppTheme.ledgerText(
                fontSize: 16.5,
                color: AppColors.muted,
              ),
            ),
          );
        }

        return Container(
          decoration: BoxDecoration(
            color: AppColors.paperWhite,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border, width: 1),
          ),
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: results.length,
            separatorBuilder: (_, _) =>
                const Divider(height: 1, thickness: 1, color: AppColors.ruleTan),
            itemBuilder: (context, index) {
              final entry = results[index];
              final isJoma = entry.type == EntryType.joma;
              return InkWell(
                key: ValueKey('search_result_${entry.id}'),
                onTap: () => onSelectDate(entry.date),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 50),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(
                            minWidth: 74,
                            maxWidth: 94,
                          ),
                          child: Text(
                            BanglaFormatters.formatDayMonth(
                              entry.date,
                              bangla: isBangla,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.uiText(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: AppColors.muted,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            entry.description,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.ledgerText(
                              fontSize: 16,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 108),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: Text(
                              BanglaFormatters.formatPaisa(
                                entry.amountPaisa,
                                withSymbol: true,
                                bangla: isBangla,
                              ),
                              style: AppTheme.ledgerText(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: isJoma
                                    ? AppColors.joma
                                    : AppColors.khoroch,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

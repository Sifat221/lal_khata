import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/bangla_formatters.dart';
import '../../../core/utils/date_key.dart';
import '../../../core/widgets/ledger_animations.dart';
import '../../../core/widgets/maroon_header.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/presentation/auth_providers.dart';
import '../domain/ledger_calculator.dart';
import '../domain/ledger_models.dart';
import 'date_jump_search_sheet.dart';
import 'ledger_providers.dart';

class LedgerPageScreen extends ConsumerStatefulWidget {
  const LedgerPageScreen({super.key, required this.dateKey});

  final String dateKey;

  static const double noColWidth = 36;
  static const double jomaColWidth = 84;
  static const double khorochColWidth = 72;
  static const double rowHeight = 51;

  @override
  ConsumerState<LedgerPageScreen> createState() => _LedgerPageScreenState();
}

class _LedgerPageScreenState extends ConsumerState<LedgerPageScreen> {
  /// `+1` when sliding forward to a later day, `-1` when sliding back to an earlier day.
  int _slideDirection = 1;
  double _horizontalDragDx = 0;

  @override
  void didUpdateWidget(covariant LedgerPageScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.dateKey != widget.dateKey) {
      _slideDirection =
          widget.dateKey.compareTo(oldWidget.dateKey) >= 0 ? 1 : -1;
    }
  }

  void _navigateDays(BuildContext context, int delta) {
    final todayKey = ref.read(todayDateKeyProvider);
    final tomorrowKey = DateKey.shiftDays(todayKey, 1);
    final target = DateKey.shiftDays(widget.dateKey, delta);

    // Section 7: tomorrow is the last allowed page.
    if (target.compareTo(tomorrowKey) > 0) {
      final l10n = AppLocalizations.of(context);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l10n.pageTomorrowLimit)));
      return;
    }

    setState(() => _slideDirection = delta >= 0 ? 1 : -1);
    context.go('/page/$target');
  }

  void _handleDelete(BuildContext context, LedgerEntry entry) {
    final user = ref.read(currentUserProvider);
    if (user == null) return;
    final repo = ref.read(ledgerRepositoryProvider);
    final l10n = AppLocalizations.of(context);

    repo.deleteEntry(user.uid, entry);

    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(l10n.entryDeleted),
        action: SnackBarAction(
          label: l10n.undo,
          onPressed: () {
            repo.addEntry(user.uid, entry);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isBangla = Localizations.localeOf(context).languageCode == 'bn';

    // When midnight passes or the app resumes on a new day while the user is
    // actively viewing "আজকের পাতা", advance cleanly to the new today page.
    ref.listen<String>(todayDateKeyProvider, (previous, next) {
      if (previous != null && previous != next && widget.dateKey == previous) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final topLocation = GoRouter.of(
            context,
          ).routerDelegate.currentConfiguration.last.matchedLocation;
          if (topLocation == '/page/$previous') {
            context.go('/page/$next');
          }
        });
      }
    });

    final todayKey = ref.watch(todayDateKeyProvider);
    final tomorrowKey = DateKey.shiftDays(todayKey, 1);

    // Clamp displayed dateKey to tomorrow at latest.
    final effectiveDateKey = widget.dateKey.compareTo(tomorrowKey) > 0
        ? tomorrowKey
        : widget.dateKey;
    final isToday = effectiveDateKey == todayKey;

    final parsedDate = DateKey.parse(effectiveDateKey);
    final dayLabel = BanglaFormatters.formatInt(
      parsedDate.day,
      bangla: isBangla,
    );
    final subtitle = BanglaFormatters.formatWeekdayDayMonth(
      effectiveDateKey,
      bangla: isBangla,
    );

    final dayAsync = ref.watch(dayLedgerProvider(effectiveDateKey));
    final monthKey = DateKey.monthOf(effectiveDateKey);
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final lastCreatedId = ref.watch(lastCreatedEntryIdProvider);
    final isForward = _slideDirection >= 0;

    return Scaffold(
      backgroundColor: AppColors.paper,
      body: Column(
        children: [
          MaroonHeader(
            title: isToday ? l10n.todaysPageTitle : l10n.otherDayPageTitle,
            subtitle: subtitle,
            leading: SizedBox(
              width: 44,
              height: 44,
              child: IconButton(
                onPressed: () => context.go('/cover'),
                tooltip: l10n.backTooltip,
                icon: const Icon(
                  Icons.chevron_left,
                  color: AppColors.gold,
                  size: 28,
                ),
              ),
            ),
            trailing: GestureDetector(
              key: const ValueKey('page_badge_btn'),
              onTap: () => showDateJumpSearchSheet(
                context,
                initialDateKey: effectiveDateKey,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.maroonDark,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.gold, width: 1),
                    ),
                    child: Text(
                      l10n.pageBadge(dayLabel),
                      style: AppTheme.uiText(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.goldLight,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          _LedgerColumnHeader(
            noLabel: l10n.colNo,
            descLabel: l10n.colDescription,
            jomaLabel: l10n.colJoma,
            khorochLabel: l10n.colKhoroch,
          ),
          Expanded(
            child: GestureDetector(
              key: const ValueKey('ledger_swipe_area'),
              behavior: HitTestBehavior.translucent,
              onHorizontalDragStart: (_) => _horizontalDragDx = 0,
              onHorizontalDragUpdate: (details) =>
                  _horizontalDragDx += details.delta.dx,
              onHorizontalDragCancel: () => _horizontalDragDx = 0,
              onHorizontalDragEnd: (details) {
                final vx = details.primaryVelocity ?? 0;
                final dx = _horizontalDragDx;
                _horizontalDragDx = 0;
                if (vx > 280 || dx > 90) {
                  _navigateDays(context, -1);
                } else if (vx < -280 || dx < -90) {
                  _navigateDays(context, 1);
                }
              },
              child: AnimatedSwitcher(
                duration: disableAnimations
                    ? Duration.zero
                    : LedgerAnimationMath.pageTurnDuration,
                reverseDuration: disableAnimations
                    ? Duration.zero
                    : LedgerAnimationMath.pageTurnDuration,
                switchInCurve: disableAnimations
                    ? Curves.linear
                    : Curves.easeInOut,
                switchOutCurve: disableAnimations
                    ? Curves.linear
                    : Curves.easeInOut,
                layoutBuilder: (currentChild, previousChildren) {
                  if (disableAnimations) {
                    return currentChild ?? const SizedBox.shrink();
                  }
                  final ordered = isForward
                      ? <Widget>[
                          ?currentChild,
                          ...previousChildren,
                        ]
                      : <Widget>[
                          ...previousChildren,
                          ?currentChild,
                        ];
                  return Stack(fit: StackFit.passthrough, children: ordered);
                },
                transitionBuilder: (child, animation) {
                  if (disableAnimations) {
                    return child;
                  }
                  final isIncoming =
                      child.key == ValueKey('page_body_$effectiveDateKey');
                  return LedgerPageTurnTransition(
                    animation: animation,
                    isIncoming: isIncoming,
                    isForward: isForward,
                    child: child,
                  );
                },
                child: KeyedSubtree(
                  key: ValueKey('page_body_$effectiveDateKey'),
                  child: dayAsync.when(
                    loading: () => _LedgerLoadingState(
                      label: l10n.loadingLabel,
                    ),
                    error: (_, _) => _LedgerErrorState(
                      message: l10n.genericError,
                      retryLabel: l10n.retryButton,
                      onRetry: () {
                        ref.invalidate(monthSummariesProvider);
                        ref.invalidate(monthEntriesProvider(monthKey));
                      },
                    ),
                    data: (snapshot) => _LedgerPageBody(
                      snapshot: snapshot,
                      isToday: isToday,
                      isBangla: isBangla,
                      disableAnimations: disableAnimations,
                      fadeInEntryId: lastCreatedId,
                      onFadeInComplete: (id) => ref
                          .read(lastCreatedEntryIdProvider.notifier)
                          .clear(id),
                      onWriteTap: () =>
                          context.push('/write?date=$effectiveDateKey'),
                      onEditEntry: (entry) => context.push(
                        '/write?edit=${entry.id}&date=${entry.date}',
                      ),
                      onDeleteEntry: (entry) => _handleDelete(context, entry),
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

class _LedgerLoadingState extends StatelessWidget {
  const _LedgerLoadingState({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(color: AppColors.maroon),
          const SizedBox(height: 12),
          Text(
            label,
            style: AppTheme.uiText(fontSize: 14, color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}

class _LedgerErrorState extends StatelessWidget {
  const _LedgerErrorState({
    required this.message,
    required this.retryLabel,
    required this.onRetry,
  });

  final String message;
  final String retryLabel;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: AppColors.paperWhite,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.marginRed, width: 1),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline,
                size: 32,
                color: AppColors.khoroch,
              ),
              const SizedBox(height: 10),
              Text(
                message,
                textAlign: TextAlign.center,
                style: AppTheme.uiText(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 14),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: ElevatedButton(
                  onPressed: onRetry,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.maroon,
                    foregroundColor: AppColors.goldLight,
                  ),
                  child: Text(retryLabel),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LedgerPageBody extends StatelessWidget {
  const _LedgerPageBody({
    required this.snapshot,
    required this.isToday,
    required this.isBangla,
    required this.disableAnimations,
    required this.fadeInEntryId,
    required this.onFadeInComplete,
    required this.onWriteTap,
    required this.onEditEntry,
    required this.onDeleteEntry,
  });

  final DayLedgerSnapshot snapshot;
  final bool isToday;
  final bool isBangla;
  final bool disableAnimations;
  final String? fadeInEntryId;
  final ValueChanged<String> onFadeInComplete;
  final VoidCallback onWriteTap;
  final ValueChanged<LedgerEntry> onEditEntry;
  final ValueChanged<LedgerEntry> onDeleteEntry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Column(
      children: [
        Expanded(
          child: Stack(
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final totalVisibleRows =
                      (constraints.maxHeight / LedgerPageScreen.rowHeight)
                          .ceil();
                  final usedRows = 1 + snapshot.entries.length;
                  final blankRows = (totalVisibleRows - usedRows).clamp(4, 30);

                  return ListView(
                    padding: EdgeInsets.zero,
                    children: [
                      // Carry forward row ("পূর্বের জের")
                      Semantics(
                        container: true,
                        label:
                            '${l10n.carryForwardLabel}, ${BanglaFormatters.formatPaisa(snapshot.carryForwardPaisa, bangla: isBangla)}',
                        child: _LedgerRowFrame(
                        minHeight: LedgerPageScreen.rowHeight,
                        backgroundColor: AppColors.paper,
                        noCell: const SizedBox.shrink(),
                        descCell: Text(
                          l10n.carryForwardLabel,
                          style: AppTheme.ledgerText(
                            fontSize: 16.5,
                            fontStyle: FontStyle.italic,
                            color: AppColors.muted,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        jomaCell: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Text(
                            BanglaFormatters.formatPaisa(
                              snapshot.carryForwardPaisa,
                              bangla: isBangla,
                            ),
                            textAlign: TextAlign.right,
                            style: AppTheme.ledgerText(
                              fontSize: 16.5,
                              color: snapshot.carryForwardPaisa < 0
                                  ? AppColors.khoroch
                                  : AppColors.ink,
                            ),
                            maxLines: 1,
                          ),
                        ),
                        khorochCell: const SizedBox.shrink(),
                      ),
                      ),

                      // Entry rows (tap to edit, swipe left to delete with Undo)
                      for (var i = 0; i < snapshot.entries.length; i++)
                        _MaybeFadeEntryRow(
                          shouldFade:
                              !disableAnimations &&
                              fadeInEntryId == snapshot.entries[i].id,
                          onFadeComplete: () =>
                              onFadeInComplete(snapshot.entries[i].id),
                          child: _DismissibleEntryRow(
                            index: i + 1,
                            entry: snapshot.entries[i],
                            isBangla: isBangla,
                            deleteLabel: l10n.deleteAction,
                            onTap: () => onEditEntry(snapshot.entries[i]),
                            onDismissed: () =>
                                onDeleteEntry(snapshot.entries[i]),
                          ),
                        ),

                      // Ruled blank filler rows
                      for (var i = 0; i < blankRows; i++)
                        const _LedgerRowFrame(
                          minHeight: LedgerPageScreen.rowHeight,
                          backgroundColor: AppColors.paper,
                          noCell: SizedBox.shrink(),
                          descCell: SizedBox.shrink(),
                          jomaCell: SizedBox.shrink(),
                          khorochCell: SizedBox.shrink(),
                        ),
                    ],
                  );
                },
              ),

              // Section 7 empty-page hint overlaid gently on the ruled blank lines
              if (snapshot.entries.isEmpty)
                Positioned.fill(
                  top: LedgerPageScreen.rowHeight + 12,
                  bottom: 76,
                  child: IgnorePointer(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 14,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.paperWhite.withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: AppColors.border,
                              width: 1,
                            ),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                l10n.pageEmptyTitle,
                                textAlign: TextAlign.center,
                                style: AppTheme.ledgerText(
                                  fontSize: 17,
                                  color: AppColors.ink,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                l10n.pageEmptySubtitle,
                                textAlign: TextAlign.center,
                                style: AppTheme.uiText(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w400,
                                  color: AppColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

              // Floating ink-blue pill button ("লিখুন")
              Positioned(
                right: 16,
                bottom: 56,
                child: Semantics(
                  button: true,
                  label: l10n.writeFabLabel,
                  excludeSemantics: true,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.ink,
                      borderRadius: BorderRadius.circular(28),
                      boxShadow: const [
                        BoxShadow(
                          color: AppColors.fabShadow,
                          blurRadius: 12,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(28),
                      child: InkWell(
                        onTap: onWriteTap,
                        borderRadius: BorderRadius.circular(28),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 48),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 10,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.edit_outlined,
                                  color: AppColors.paperWhite,
                                  size: 19,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  l10n.writeFabLabel,
                                  style: AppTheme.uiText(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.paperWhite,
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
              ),
            ],
          ),
        ),

        // Double horizontal red rule separating body from totals footer
        const _DoubleRedHorizontalRule(),

        // Footer totals: আজকের যোগফল + পরের পাতায় জের
        Semantics(
          container: true,
          label:
              '${isToday ? l10n.todaysTotalLabel : l10n.daysTotalLabel}, '
              '${l10n.colJoma} ${BanglaFormatters.formatPaisa(snapshot.dayJomaPaisa, bangla: isBangla)}, '
              '${l10n.colKhoroch} ${BanglaFormatters.formatPaisa(snapshot.dayKhorochPaisa, bangla: isBangla)}',
          child: _LedgerRowFrame(
          minHeight: 46,
          backgroundColor: AppColors.paperDark,
          noCell: const SizedBox.shrink(),
          descCell: Text(
            isToday ? l10n.todaysTotalLabel : l10n.daysTotalLabel,
            style: AppTheme.uiText(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          jomaCell: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(
              BanglaFormatters.formatPaisa(
                snapshot.dayJomaPaisa,
                bangla: isBangla,
              ),
              textAlign: TextAlign.right,
              style: AppTheme.ledgerText(
                fontSize: 16.5,
                fontWeight: FontWeight.w700,
                color: AppColors.joma,
              ),
              maxLines: 1,
            ),
          ),
          khorochCell: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(
              BanglaFormatters.formatPaisa(
                snapshot.dayKhorochPaisa,
                bangla: isBangla,
              ),
              textAlign: TextAlign.right,
              style: AppTheme.ledgerText(
                fontSize: 16.5,
                fontWeight: FontWeight.w700,
                color: AppColors.khoroch,
              ),
              maxLines: 1,
            ),
          ),
        ),
        ),
        Semantics(
          container: true,
          label:
              '${l10n.nextPageCarryLabel}, ${BanglaFormatters.formatPaisa(snapshot.closingCarryPaisa, bangla: isBangla)}',
          child: _LedgerRowFrame(
          minHeight: 46,
          backgroundColor: AppColors.paperDark,
          showBottomRule: false,
          noCell: const SizedBox.shrink(),
          descCell: Text(
            l10n.nextPageCarryLabel,
            style: AppTheme.ledgerText(
              fontSize: 16,
              fontStyle: FontStyle.italic,
              color: AppColors.muted,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          jomaCell: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(
              BanglaFormatters.formatPaisa(
                snapshot.closingCarryPaisa,
                bangla: isBangla,
              ),
              textAlign: TextAlign.right,
              style: AppTheme.ledgerText(
                fontSize: 16.5,
                fontWeight: FontWeight.w700,
                color: snapshot.closingCarryPaisa < 0
                    ? AppColors.khoroch
                    : AppColors.ink,
              ),
              maxLines: 1,
            ),
          ),
          khorochCell: const SizedBox.shrink(),
        ),
        ),
      ],
    );
  }
}

class _MaybeFadeEntryRow extends StatelessWidget {
  const _MaybeFadeEntryRow({
    required this.shouldFade,
    required this.onFadeComplete,
    required this.child,
  });

  final bool shouldFade;
  final VoidCallback onFadeComplete;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!shouldFade) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: LedgerAnimationMath.entryFadeDuration,
      curve: Curves.easeOut,
      onEnd: onFadeComplete,
      builder: (context, opacity, inner) =>
          Opacity(opacity: opacity, child: inner),
      child: child,
    );
  }
}

class _DismissibleEntryRow extends StatelessWidget {
  const _DismissibleEntryRow({
    required this.index,
    required this.entry,
    required this.isBangla,
    required this.deleteLabel,
    required this.onTap,
    required this.onDismissed,
  });

  final int index;
  final LedgerEntry entry;
  final bool isBangla;
  final String deleteLabel;
  final VoidCallback onTap;
  final VoidCallback onDismissed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isJoma = entry.type == EntryType.joma;
    final formattedAmount = BanglaFormatters.formatPaisa(
      entry.amountPaisa,
      bangla: isBangla,
    );

    return Semantics(
      button: true,
      label: l10n.semanticsEntryRow(
        entry.description,
        isJoma ? l10n.typeJoma : l10n.typeKhoroch,
        formattedAmount,
      ),
      child: Dismissible(
        key: ValueKey('entry_${entry.id}'),
        direction: DismissDirection.endToStart,
        onDismissed: (_) => onDismissed(),
        background: Container(
          constraints: const BoxConstraints(
            minHeight: LedgerPageScreen.rowHeight,
          ),
          color: AppColors.khoroch,
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                deleteLabel,
                style: AppTheme.uiText(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.paperWhite,
                ),
              ),
              const SizedBox(width: 6),
              const Icon(
                Icons.delete_outline,
                color: AppColors.paperWhite,
                size: 20,
              ),
            ],
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: _LedgerRowFrame(
            minHeight: LedgerPageScreen.rowHeight,
            backgroundColor: AppColors.paper,
            noCell: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                BanglaFormatters.formatInt(index, bangla: isBangla),
                textAlign: TextAlign.center,
                style: AppTheme.ledgerText(
                  fontSize: 14.5,
                  color: AppColors.muted,
                ),
              ),
            ),
            descCell: Text(
              entry.description,
              style: AppTheme.ledgerText(fontSize: 16.5, color: AppColors.ink),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            jomaCell: isJoma
                ? FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      formattedAmount,
                      textAlign: TextAlign.right,
                      style: AppTheme.ledgerText(
                        fontSize: 16.5,
                        color: AppColors.joma,
                      ),
                      maxLines: 1,
                    ),
                  )
                : const SizedBox.shrink(),
            khorochCell: !isJoma
                ? FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      formattedAmount,
                      textAlign: TextAlign.right,
                      style: AppTheme.ledgerText(
                        fontSize: 16.5,
                        color: AppColors.khoroch,
                      ),
                      maxLines: 1,
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ),
      ),
    );
  }
}

class _LedgerColumnHeader extends StatelessWidget {
  const _LedgerColumnHeader({
    required this.noLabel,
    required this.descLabel,
    required this.jomaLabel,
    required this.khorochLabel,
  });

  final String noLabel;
  final String descLabel;
  final String jomaLabel;
  final String khorochLabel;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _LedgerRowFrame(
          minHeight: 40,
          backgroundColor: AppColors.paperWhite,
          showBottomRule: false,
          noCell: Text(
            noLabel,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.uiText(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.muted,
            ),
          ),
          descCell: Text(
            descLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.uiText(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.muted,
            ),
          ),
          jomaCell: Text(
            jomaLabel,
            textAlign: TextAlign.right,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.uiText(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: AppColors.joma,
            ),
          ),
          khorochCell: Text(
            khorochLabel,
            textAlign: TextAlign.right,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.uiText(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: AppColors.khoroch,
            ),
          ),
        ),
        Container(height: 1.5, color: AppColors.marginRed),
      ],
    );
  }
}

/// Custom 4-column ruled ledger row (`নং || বিবরণ | জমা | খরচ`) with authentic
/// double left red margin lines and single red column dividers.
class _LedgerRowFrame extends StatelessWidget {
  const _LedgerRowFrame({
    required this.minHeight,
    required this.backgroundColor,
    required this.noCell,
    required this.descCell,
    required this.jomaCell,
    required this.khorochCell,
    this.showBottomRule = true,
  });

  final double minHeight;
  final Color backgroundColor;
  final Widget noCell;
  final Widget descCell;
  final Widget jomaCell;
  final Widget khorochCell;
  final bool showBottomRule;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(minHeight: minHeight),
      decoration: BoxDecoration(
        color: backgroundColor,
        border: showBottomRule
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
              width: LedgerPageScreen.noColWidth,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: noCell,
                ),
              ),
            ),
            // Double vertical red margin line between নং and বিবরণ
            const SizedBox(
              width: 1,
              child: ColoredBox(color: AppColors.marginRed),
            ),
            const SizedBox(width: 2),
            const SizedBox(
              width: 1,
              child: ColoredBox(color: AppColors.marginRed),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                child: Align(alignment: Alignment.centerLeft, child: descCell),
              ),
            ),
            const SizedBox(
              width: 1,
              child: ColoredBox(color: AppColors.marginRed),
            ),
            SizedBox(
              width: LedgerPageScreen.jomaColWidth,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Align(alignment: Alignment.centerRight, child: jomaCell),
              ),
            ),
            const SizedBox(
              width: 1,
              child: ColoredBox(color: AppColors.marginRed),
            ),
            SizedBox(
              width: LedgerPageScreen.khorochColWidth,
              child: Padding(
                padding: const EdgeInsets.only(
                  left: 6,
                  right: 10,
                  top: 6,
                  bottom: 6,
                ),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: khorochCell,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DoubleRedHorizontalRule extends StatelessWidget {
  const _DoubleRedHorizontalRule();

  @override
  Widget build(BuildContext context) {
    return const Column(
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
          child: ColoredBox(color: AppColors.paper),
        ),
        SizedBox(
          height: 1,
          width: double.infinity,
          child: ColoredBox(color: AppColors.marginRed),
        ),
      ],
    );
  }
}

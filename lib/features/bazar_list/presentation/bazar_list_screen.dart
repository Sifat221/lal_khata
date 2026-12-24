import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/bangla_formatters.dart';
import '../../../core/widgets/maroon_header.dart';
import '../../../core/widgets/paper_scaffold.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../ledger/domain/ledger_models.dart';
import '../../ledger/presentation/opening_balances_sheet.dart';
import '../../write/domain/write_prefill.dart';
import '../domain/bazar_list_models.dart';
import 'bazar_list_providers.dart';

/// Full-screen shopping checklist (`বাজারের ফর্দ`, route `/list`), no bottom nav.
class BazarListScreen extends ConsumerStatefulWidget {
  const BazarListScreen({super.key});

  @override
  ConsumerState<BazarListScreen> createState() => _BazarListScreenState();
}

class _BazarListScreenState extends ConsumerState<BazarListScreen> {
  final _nameCtrl = TextEditingController();
  int? _estimatePaisa;

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickEstimate(AppLocalizations l10n) async {
    final result = await showBanglaAmountKeypadSheet(
      context,
      title: l10n.bazarListEstimateHint,
      initialPaisa: _estimatePaisa ?? 0,
      keyPrefix: 'bazar_estimate_kp',
    );
    if (result != null && mounted) {
      setState(() {
        _estimatePaisa = result > 0 ? result : null;
      });
    }
  }

  void _addItem(AppLocalizations l10n) {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l10n.bazarListErrorEnterName)));
      return;
    }
    final user = ref.read(currentUserProvider);
    if (user == null) return;

    ref.read(bazarListRepositoryProvider).addItem(
      user.uid,
      name: name,
      estimatePaisa: _estimatePaisa,
      now: ref.read(clockProvider)(),
    );
    _nameCtrl.clear();
    setState(() => _estimatePaisa = null);
  }

  void _openPrefilledWrite(List<BazarListItem> items) {
    final checkedItems = items.where((item) => item.checked).toList();
    if (checkedItems.isEmpty) return;

    final todayKey = ref.read(todayDateKeyProvider);
    final checkedTotal = BazarListCalculator.checkedTotalPaisa(items);
    final description = BazarListCalculator.buildPrefilledDescription(
      checkedItems,
    );

    context.push(
      '/write?date=$todayKey',
      extra: WritePrefill(
        type: EntryType.khoroch,
        category: EntryCategory.bazar,
        amountPaisa: checkedTotal > 0 ? checkedTotal : null,
        description: description,
        checkedListItemIds: checkedItems.map((i) => i.id).toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isBangla = Localizations.localeOf(context).languageCode == 'bn';
    final user = ref.watch(currentUserProvider);
    final itemsAsync = ref.watch(bazarListItemsProvider);

    final items = itemsAsync.valueOrNull ?? const <BazarListItem>[];
    final estimatedTotal = BazarListCalculator.estimatedTotalPaisa(items);
    final hasChecked = items.any((item) => item.checked);

    return PaperScaffold(
      header: KhataHeader(
        title: l10n.bazarListTitle,
        subtitle: l10n.bazarListSubtitle,
        leading: SizedBox(
          width: 44,
          height: 44,
          child: IconButton(
            key: const ValueKey('bazar_list_back_btn'),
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
      ),
      body: Column(
        children: [
          // 1. Ruled checklist body
          Expanded(
            child: itemsAsync.when(
              loading: () => const Center(
                child: CircularProgressIndicator(color: AppColors.maroon),
              ),
              error: (_, _) => Center(
                child: Text(
                  l10n.genericError,
                  style: AppTheme.uiText(color: AppColors.khoroch),
                ),
              ),
              data: (list) {
                if (list.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 22,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.paperWhite,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.border, width: 1),
                        ),
                        child: Text(
                          l10n.bazarListEmpty,
                          textAlign: TextAlign.center,
                          style: AppTheme.ledgerText(
                            fontSize: 17,
                            color: AppColors.muted,
                          ),
                        ),
                      ),
                    ),
                  );
                }

                return ListView.builder(
                  padding: EdgeInsets.zero,
                  itemCount: list.length,
                  itemBuilder: (context, index) {
                    final item = list[index];
                    return _BazarRuledItemRow(
                      item: item,
                      isBangla: isBangla,
                      checkedSemanticsLabel: l10n.bazarListCheckedSemantics,
                      deleteLabel: l10n.deleteAction,
                      onToggle: (next) {
                        if (user == null) return;
                        ref
                            .read(bazarListRepositoryProvider)
                            .toggleChecked(
                              user.uid,
                              itemId: item.id,
                              checked: next,
                            );
                      },
                      onDelete: () {
                        if (user == null) return;
                        ref
                            .read(bazarListRepositoryProvider)
                            .deleteItem(user.uid, item.id);
                      },
                    );
                  },
                );
              },
            ),
          ),

          // 2. Add-item bar above pinned footer
          Container(
            decoration: const BoxDecoration(
              color: AppColors.paperWhite,
              border: Border(
                top: BorderSide(color: AppColors.marginRed, width: 1.2),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const ValueKey('bazar_item_name_field'),
                  controller: _nameCtrl,
                  maxLength: 80,
                  buildCounter:
                      (
                        _, {
                        required currentLength,
                        required isFocused,
                        required maxLength,
                      }) => null,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _addItem(l10n),
                  style: AppTheme.ledgerText(fontSize: 17, color: AppColors.ink),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: l10n.bazarListItemHint,
                    hintStyle: AppTheme.uiText(
                      fontSize: 14,
                      fontWeight: FontWeight.w400,
                      color: AppColors.muted,
                    ),
                    filled: true,
                    fillColor: AppColors.paper,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 11,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(
                        color: AppColors.ink,
                        width: 1.4,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Material(
                        color: AppColors.paper,
                        borderRadius: BorderRadius.circular(8),
                        child: InkWell(
                          key: const ValueKey('bazar_item_estimate_btn'),
                          onTap: () => _pickEstimate(l10n),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 48),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: AppColors.border),
                            ),
                            alignment: Alignment.centerLeft,
                            child: Text(
                              _estimatePaisa != null
                                  ? BanglaFormatters.formatPaisa(
                                      _estimatePaisa!,
                                      withSymbol: true,
                                      bangla: isBangla,
                                    )
                                  : l10n.bazarListEstimateHint,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _estimatePaisa != null
                                  ? AppTheme.ledgerText(
                                      fontSize: 16.5,
                                      color: AppColors.ink,
                                    )
                                  : AppTheme.uiText(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w400,
                                      color: AppColors.muted,
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(
                        minHeight: 48,
                        minWidth: 88,
                      ),
                      child: ElevatedButton(
                        key: const ValueKey('bazar_item_add_btn'),
                        onPressed: () => _addItem(l10n),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.ink,
                          foregroundColor: AppColors.paperWhite,
                          elevation: 0,
                          shadowColor: Colors.transparent,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: Text(
                          l10n.bazarListAddButton,
                          style: AppTheme.uiText(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.paperWhite,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // 3. Pinned footer: estimated total + "বাজার শেষ, খাতায় লিখুন"
          Container(
            decoration: const BoxDecoration(
              color: AppColors.paperDark,
              border: Border(
                top: BorderSide(color: AppColors.border, width: 1),
              ),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      l10n.bazarListEstimatedTotal(
                        BanglaFormatters.formatPaisa(
                          estimatedTotal,
                          withSymbol: true,
                          bangla: isBangla,
                        ),
                      ),
                      key: const ValueKey('bazar_estimated_total'),
                      textAlign: TextAlign.center,
                      style: AppTheme.ledgerText(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: ElevatedButton(
                        key: const ValueKey('bazar_finish_btn'),
                        onPressed: hasChecked
                            ? () => _openPrefilledWrite(items)
                            : null,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.maroon,
                          foregroundColor: AppColors.goldLight,
                          disabledBackgroundColor: AppColors.border,
                          disabledForegroundColor: AppColors.muted,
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
                          l10n.bazarListFinishButton,
                          textAlign: TextAlign.center,
                          style: AppTheme.uiText(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: hasChecked
                                ? AppColors.goldLight
                                : AppColors.muted,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BazarRuledItemRow extends StatelessWidget {
  const _BazarRuledItemRow({
    required this.item,
    required this.isBangla,
    required this.checkedSemanticsLabel,
    required this.deleteLabel,
    required this.onToggle,
    required this.onDelete,
  });

  final BazarListItem item;
  final bool isBangla;
  final String checkedSemanticsLabel;
  final String deleteLabel;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final hasEstimate = item.estimatePaisa != null && item.estimatePaisa! > 0;

    return Dismissible(
      key: ValueKey('bazar_item_${item.id}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onDelete(),
      background: Container(
        constraints: const BoxConstraints(minHeight: 48),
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
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        decoration: const BoxDecoration(
          color: AppColors.paper,
          border: Border(
            bottom: BorderSide(color: AppColors.ruleTan, width: 1),
          ),
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 44x44 checkbox with semantics "কেনা হয়েছে"
              Semantics(
                checked: item.checked,
                label: checkedSemanticsLabel,
                child: SizedBox(
                  width: 48,
                  child: Center(
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: Checkbox(
                        key: ValueKey('bazar_check_${item.id}'),
                        value: item.checked,
                        activeColor: AppColors.joma,
                        checkColor: AppColors.paperWhite,
                        side: const BorderSide(
                          color: AppColors.ink,
                          width: 1.5,
                        ),
                        onChanged: (v) => onToggle(v ?? false),
                      ),
                    ),
                  ),
                ),
              ),
              // Double vertical red margin matching ledger style
              const SizedBox(
                width: 1,
                child: ColoredBox(color: AppColors.marginRed),
              ),
              const SizedBox(width: 2),
              const SizedBox(
                width: 1,
                child: ColoredBox(color: AppColors.marginRed),
              ),
              // Item name (Tiro Bangla 17/26) + optional estimate on right
              Expanded(
                child: InkWell(
                  onTap: () => onToggle(!item.checked),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.ledgerText(
                              fontSize: 17,
                              height: 26 / 17,
                              color: item.checked
                                  ? AppColors.muted
                                  : AppColors.ink,
                            ).copyWith(
                              decoration: item.checked
                                  ? TextDecoration.lineThrough
                                  : TextDecoration.none,
                              decorationColor: AppColors.muted,
                            ),
                          ),
                        ),
                        if (hasEstimate) ...[
                          const SizedBox(width: 10),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 112),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Text(
                                BanglaFormatters.formatPaisa(
                                  item.estimatePaisa!,
                                  withSymbol: true,
                                  bangla: isBangla,
                                ),
                                style: AppTheme.ledgerText(
                                  fontSize: 16,
                                  color: AppColors.muted,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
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

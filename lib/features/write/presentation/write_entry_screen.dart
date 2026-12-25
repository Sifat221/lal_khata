import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/platform_capabilities.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/bangla_formatters.dart';
import '../../../core/utils/date_key.dart';
import '../../../core/widgets/bangla_keypad.dart';
import '../../../core/widgets/maroon_header.dart';
import '../../../core/widgets/segmented_toggle.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../bazar_list/presentation/bazar_list_providers.dart';
import '../../ledger/data/ledger_repository.dart'
    show OpeningDateViolationException;
import '../../ledger/domain/ledger_models.dart';
import '../../ledger/presentation/ledger_providers.dart';
import '../domain/mobile_money_sms_parser.dart';
import '../domain/write_prefill.dart';

class WriteEntryScreen extends ConsumerStatefulWidget {
  const WriteEntryScreen({
    super.key,
    required this.dateKey,
    this.editEntryId,
    this.prefill,
  });

  final String dateKey;
  final String? editEntryId;
  final WritePrefill? prefill;

  bool get isEditMode => editEntryId != null && editEntryId!.isNotEmpty;

  @override
  ConsumerState<WriteEntryScreen> createState() => _WriteEntryScreenState();
}

class _WriteEntryScreenState extends ConsumerState<WriteEntryScreen> {
  final _descController = TextEditingController();

  late String _selectedDateKey;
  bool _userPickedCustomDate = false;
  bool _rolledOverToNewToday = false;
  EntryType _type = EntryType.khoroch;
  EntryCategory? _category = EntryCategory.food;
  PaymentSource _source = PaymentSource.cash;
  String _rawAmount = '';

  LedgerEntry? _editingEntry;
  bool _loadingEdit = false;

  @override
  void initState() {
    super.initState();
    _selectedDateKey = widget.dateKey;
    if (widget.isEditMode) {
      _loadExistingEntry();
    } else if (widget.prefill != null) {
      _applyPrefill(widget.prefill!);
    }
  }

  void _applyPrefill(WritePrefill prefill) {
    _type = prefill.type;
    _category = prefill.category;
    if (prefill.source != null) {
      _source = prefill.source!;
    }
    if (prefill.description != null && prefill.description!.isNotEmpty) {
      _descController.text = prefill.description!.length > 200
          ? prefill.description!.substring(0, 200)
          : prefill.description!;
    }
    if (prefill.amountPaisa != null && prefill.amountPaisa! > 0) {
      _rawAmount = _paisaToRawInput(prefill.amountPaisa!);
    }
  }

  Future<void> _loadExistingEntry() async {
    setState(() => _loadingEdit = true);
    final user = ref.read(currentUserProvider);
    if (user == null) {
      if (mounted) setState(() => _loadingEdit = false);
      return;
    }

    final existing = await ref
        .read(ledgerRepositoryProvider)
        .getEntryById(user.uid, widget.editEntryId!);

    if (!mounted) return;
    setState(() {
      _loadingEdit = false;
      if (existing != null) {
        _editingEntry = existing;
        _type = existing.type;
        _descController.text = existing.description;
        _rawAmount = _paisaToRawInput(existing.amountPaisa);
        _category = existing.category;
        _source = existing.source;
        _selectedDateKey = existing.date;
      }
    });
  }

  static String _paisaToRawInput(int paisa) {
    final whole = paisa ~/ 100;
    final rem = paisa % 100;
    if (rem == 0) return '$whole';
    return '$whole.${rem.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _descController.dispose();
    super.dispose();
  }

  Future<void> _openSmsPasteSheet(AppLocalizations l10n) async {
    final parsed = await showModalBottomSheet<ParsedMobileMoneySms>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const _SmsPasteSheet(),
    );

    if (parsed == null || !mounted) return;
    final baseDesc = parsed.type == EntryType.joma
        ? l10n.smsDescReceived
        : l10n.smsDescSent;
    final fullDesc = parsed.counterpartyNumber != null
        ? '$baseDesc ${parsed.counterpartyNumber}'
        : baseDesc;

    setState(() {
      _type = parsed.type;
      _source = PaymentSource.bkash;
      _rawAmount = _paisaToRawInput(parsed.amountPaisa);
      _descController.text = fullDesc;
      if (parsed.type == EntryType.joma) {
        _category = null;
      }
    });
  }

  Future<void> _pickDate() async {
    final todayKey = ref.read(todayDateKeyProvider);
    final todayDt = DateKey.parse(todayKey);
    final tomorrowDt = DateKey.parse(DateKey.shiftDays(todayKey, 1));
    final openingDate =
        ref.read(userProfileProvider).valueOrNull?.openingDate ?? '';
    final rawFirstDt = openingDate.isNotEmpty
        ? DateKey.parse(openingDate)
        : DateTime(todayDt.year - 10, 1, 1);
    final firstDt = rawFirstDt.isAfter(tomorrowDt) ? tomorrowDt : rawFirstDt;
    final initialDt = DateKey.parse(_selectedDateKey);
    final clampedInitial = initialDt.isAfter(tomorrowDt)
        ? tomorrowDt
        : (initialDt.isBefore(firstDt) ? firstDt : initialDt);

    final picked = await showDatePicker(
      context: context,
      initialDate: clampedInitial,
      firstDate: firstDt,
      lastDate: tomorrowDt,
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedDateKey = DateKey.fromDateTime(picked);
        _userPickedCustomDate = true;
      });
    }
  }

  Future<void> _confirmDelete(AppLocalizations l10n) async {
    final existing = _editingEntry;
    final user = ref.read(currentUserProvider);
    if (existing == null || user == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        backgroundColor: AppColors.paperWhite,
        title: Text(
          l10n.writeDeleteConfirmTitle,
          style: AppTheme.ledgerText(fontSize: 20, color: AppColors.maroon),
        ),
        content: Text(
          l10n.writeDeleteConfirmBody,
          style: AppTheme.uiText(
            fontSize: 14,
            fontWeight: FontWeight.w400,
            color: AppColors.ink,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dlgCtx).pop(false),
            child: Text(l10n.bakiCancelButton),
          ),
          ElevatedButton(
            key: const ValueKey('write_delete_confirm_btn'),
            onPressed: () => Navigator.of(dlgCtx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.khoroch,
              foregroundColor: AppColors.paperWhite,
            ),
            child: Text(l10n.writeDeleteConfirmAction),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    ref.read(ledgerRepositoryProvider).deleteEntry(user.uid, existing);
    _close();
  }

  void _submit(AppLocalizations l10n) {
    final description = _descController.text.trim();
    final amountPaisa = BanglaFormatters.parseTakaToPaisa(_rawAmount);

    if (description.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l10n.errorEnterDescription)));
      return;
    }
    if (amountPaisa <= 0) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l10n.errorEnterAmount)));
      return;
    }

    final user = ref.read(currentUserProvider);
    if (user == null) return;

    final openingDate =
        ref.read(userProfileProvider).valueOrNull?.openingDate ?? '';
    if (openingDate.isNotEmpty && _selectedDateKey.compareTo(openingDate) < 0) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l10n.errorDateBeforeOpening)));
      return;
    }

    try {
      final existing = _editingEntry;
      if (existing != null) {
        final updated = existing.copyWith(
          type: _type,
          amountPaisa: amountPaisa,
          description: description,
          category: _category,
          source: _source,
          date: _selectedDateKey,
          monthKey: DateKey.monthOf(_selectedDateKey),
        );
        ref
            .read(ledgerRepositoryProvider)
            .updateEntry(user.uid, previous: existing, next: updated);
      } else {
        final entry = LedgerEntry(
          id: '',
          type: _type,
          amountPaisa: amountPaisa,
          description: description,
          category: _category,
          source: _source,
          date: _selectedDateKey,
          monthKey: DateKey.monthOf(_selectedDateKey),
          createdAt: ref.read(clockProvider)(),
        );
        final saved = ref.read(ledgerRepositoryProvider).addEntry(user.uid, entry);
        ref.read(lastCreatedEntryIdProvider.notifier).markCreated(saved.id);

        // C3: Remove checked items from `বাজারের ফর্দ` once the entry is saved.
        final checkedIds = widget.prefill?.checkedListItemIds ?? const [];
        if (checkedIds.isNotEmpty) {
          ref.read(bazarListRepositoryProvider).deleteItems(user.uid, checkedIds);
        }
      }
    } on OpeningDateViolationException {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l10n.errorDateBeforeOpening)));
      return;
    }

    _close();
  }

  void _close() {
    if (_rolledOverToNewToday) {
      context.go('/page/$_selectedDateKey');
    } else if (context.canPop()) {
      context.pop();
    } else {
      context.go('/page/$_selectedDateKey');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isBangla = Localizations.localeOf(context).languageCode == 'bn';

    // If Write stays open past midnight (or resumes on a new day) on the
    // default today date, roll the target date forward automatically.
    ref.listen<String>(todayDateKeyProvider, (previous, next) {
      if (!widget.isEditMode &&
          !_userPickedCustomDate &&
          previous != null &&
          previous != next &&
          _selectedDateKey == previous) {
        setState(() {
          _selectedDateKey = next;
          _rolledOverToNewToday = true;
        });
      }
    });

    final todayKey = ref.watch(todayDateKeyProvider);
    ref.watch(userProfileProvider);
    final isToday = _selectedDateKey == todayKey;

    final parsedDate = DateKey.parse(_selectedDateKey);
    final dayLabel = BanglaFormatters.formatInt(
      parsedDate.day,
      bangla: isBangla,
    );
    final weekdayDayMonth = BanglaFormatters.formatWeekdayDayMonth(
      _selectedDateKey,
      bangla: isBangla,
    );
    final headerSubtitle = isToday
        ? l10n.writeSubtitleToday(dayLabel)
        : l10n.writeSubtitleDate(
            dayLabel,
            BanglaFormatters.formatDayMonth(_selectedDateKey, bangla: isBangla),
          );

    final amountColor = _type == EntryType.joma
        ? AppColors.joma
        : AppColors.khoroch;
    final formattedAmount = BanglaFormatters.formatRawAmountInput(
      _rawAmount,
      bangla: isBangla,
    );

    return Scaffold(
      backgroundColor: AppColors.paper,
      body: Column(
        children: [
          MaroonHeader(
            title: widget.isEditMode ? l10n.editEntryTitle : l10n.newEntryTitle,
            subtitle: headerSubtitle,
            leading: SizedBox(
              width: 44,
              height: 44,
              child: IconButton(
                onPressed: _close,
                tooltip: l10n.closeTooltip,
                icon: const Icon(
                  Icons.close,
                  color: AppColors.gold,
                  size: 24,
                ),
              ),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  button: true,
                  label: l10n.smsPasteTitle,
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: IconButton(
                      key: const ValueKey('write_sms_paste_btn'),
                      onPressed: () => _openSmsPasteSheet(l10n),
                      tooltip: l10n.smsPasteTitle,
                      icon: const Icon(
                        Icons.content_paste,
                        color: AppColors.gold,
                        size: 22,
                      ),
                    ),
                  ),
                ),
                if (widget.isEditMode && _editingEntry != null)
                  SizedBox(
                    width: 44,
                    height: 44,
                    child: IconButton(
                      key: const ValueKey('write_delete_btn'),
                      onPressed: () => _confirmDelete(l10n),
                      tooltip: l10n.deleteAction,
                      icon: const Icon(
                        Icons.delete_outline,
                        color: AppColors.gold,
                        size: 23,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: SafeArea(
              top: false,
              child: _loadingEdit
                  ? const Center(
                      child: CircularProgressIndicator(color: AppColors.maroon),
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // 1. জমা | খরচ toggle
                        SegmentedToggle<EntryType>(
                          borderRadius: 12,
                          fontSize: 15.5,
                          selected: _type,
                          options: [
                            SegmentedOption(
                              key: const ValueKey('write_type_joma'),
                              value: EntryType.joma,
                              label: l10n.typeJoma,
                              activeColor: AppColors.joma,
                            ),
                            SegmentedOption(
                              key: const ValueKey('write_type_khoroch'),
                              value: EntryType.khoroch,
                              label: l10n.typeKhoroch,
                              activeColor: AppColors.khoroch,
                            ),
                          ],
                          onChanged: (next) => setState(() {
                            _type = next;
                            if (next == EntryType.joma) {
                              _category = null;
                            }
                          }),
                        ),
                        const SizedBox(height: 16),

                        // 2. বিবরণ underlined input
                        Text(
                          l10n.descriptionLabel,
                          style: AppTheme.uiText(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: AppColors.muted,
                          ),
                        ),
                        TextField(
                          key: const ValueKey('write_desc_field'),
                          controller: _descController,
                          maxLength: 200,
                          buildCounter:
                              (
                                _, {
                                required currentLength,
                                required isFocused,
                                required maxLength,
                              }) => null,
                          textInputAction: TextInputAction.done,
                          style: AppTheme.ledgerText(
                            fontSize: 19,
                            color: AppColors.ink,
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            contentPadding: const EdgeInsets.only(
                              top: 6,
                              bottom: 8,
                            ),
                            hintText: l10n.descriptionHint,
                            hintStyle: AppTheme.ledgerText(
                              fontSize: 18,
                              color: AppColors.muted.withValues(alpha: 0.5),
                            ),
                            enabledBorder: const UnderlineInputBorder(
                              borderSide: BorderSide(
                                color: AppColors.ink,
                                width: 1.8,
                              ),
                            ),
                            focusedBorder: const UnderlineInputBorder(
                              borderSide: BorderSide(
                                color: AppColors.ink,
                                width: 2.2,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // 3. টাকার অঙ্ক big display
                        Text(
                          l10n.amountLabel,
                          textAlign: TextAlign.center,
                          style: AppTheme.uiText(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: AppColors.muted,
                          ),
                        ),
                        const SizedBox(height: 4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            formattedAmount,
                            key: const ValueKey('write_amount_display'),
                            textAlign: TextAlign.center,
                            style: AppTheme.ledgerText(
                              fontSize: 48,
                              fontWeight: FontWeight.w400,
                              color: amountColor,
                              height: 1.15,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // 4. Category chips
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (var i = 0;
                                  i < EntryCategory.chipValues.length;
                                  i++) ...[
                                if (i > 0) const SizedBox(width: 8),
                                _CategoryChip(
                                  label: EntryCategory.chipValues[i]
                                      .localizedLabel(l10n),
                                  selected:
                                      _category == EntryCategory.chipValues[i],
                                  onTap: () => setState(() {
                                    final tapped = EntryCategory.chipValues[i];
                                    _category = _category == tapped
                                        ? null
                                        : tapped;
                                  }),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        // 5. হাতে নগদ | বিকাশ | কার্ড source selector
                        SegmentedToggle<PaymentSource>(
                          borderRadius: 10,
                          fontSize: 13.5,
                          selected: _source,
                          options: [
                            for (final source in PaymentSource.values)
                              SegmentedOption(
                                value: source,
                                label: source.localizedLabel(l10n),
                                activeColor: AppColors.ink,
                              ),
                          ],
                          onChanged: (next) => setState(() => _source = next),
                        ),
                        const SizedBox(height: 14),

                        // 6. Custom Bangla keypad
                        BanglaKeypad(
                          isBangla: isBangla,
                          backspaceTooltip: l10n.backspaceTooltip,
                          enablePhysicalKeyboard: ref
                              .watch(platformCapabilitiesProvider)
                              .supportsPhysicalKeyboardKeypad,
                          onDigit: (d) => setState(
                            () => _rawAmount = BanglaKeypad.appendDigit(
                              _rawAmount,
                              d,
                            ),
                          ),
                          onDecimal: () => setState(
                            () => _rawAmount = BanglaKeypad.appendDecimal(
                              _rawAmount,
                            ),
                          ),
                          onBackspace: () => setState(
                            () => _rawAmount = BanglaKeypad.backspace(
                              _rawAmount,
                            ),
                          ),
                          onClear: () => setState(() => _rawAmount = ''),
                          onEnter: () => _submit(l10n),
                        ),
                        const SizedBox(height: 14),

                        // 7. Tappable footer date caption + submit button
                        Semantics(
                          button: true,
                          label: l10n.writeChangeDateTooltip,
                          child: InkWell(
                            key: const ValueKey('write_date_caption'),
                            onTap: _pickDate,
                            borderRadius: BorderRadius.circular(8),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 44),
                              child: Center(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 6,
                                  ),
                                  child: Text(
                                    l10n.writeFooterNote(
                                      dayLabel,
                                      weekdayDayMonth,
                                    ),
                                    textAlign: TextAlign.center,
                                    style: AppTheme.uiText(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w500,
                                      color: AppColors.muted,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 52),
                          child: ElevatedButton(
                            key: const ValueKey('write_submit_btn'),
                            onPressed: () => _submit(l10n),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.maroon,
                              foregroundColor: AppColors.goldLight,
                              elevation: 0,
                              shadowColor: Colors.transparent,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: Text(
                              widget.isEditMode
                                  ? l10n.writeSaveChangesButton
                                  : l10n.writeSubmitButton,
                              style: AppTheme.uiText(
                                fontSize: 17,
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
          ),
        ],
      ),
    );
  }
}

/// C4 paste-only mobile money SMS bottom sheet (`মেসেজ থেকে লিখুন`).
class _SmsPasteSheet extends StatefulWidget {
  const _SmsPasteSheet();

  @override
  State<_SmsPasteSheet> createState() => _SmsPasteSheetState();
}

class _SmsPasteSheetState extends State<_SmsPasteSheet> {
  final _smsCtrl = TextEditingController();
  ParsedMobileMoneySms? _parsed;
  bool _notFound = false;

  @override
  void dispose() {
    _smsCtrl.dispose();
    super.dispose();
  }

  void _parseNow() {
    final result = parseMobileMoneySms(_smsCtrl.text);
    setState(() {
      _parsed = result;
      _notFound = result == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isBangla = Localizations.localeOf(context).languageCode == 'bn';
    final parsed = _parsed;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          18,
          10,
          18,
          MediaQuery.of(context).viewInsets.bottom + 18,
        ),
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
                l10n.smsPasteTitle,
                style: AppTheme.ledgerText(
                  fontSize: 22,
                  color: AppColors.maroon,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey('sms_paste_input'),
                controller: _smsCtrl,
                minLines: 3,
                maxLines: 5,
                onChanged: (_) {
                  if (_parsed != null || _notFound) {
                    setState(() {
                      _parsed = null;
                      _notFound = false;
                    });
                  }
                },
                style: AppTheme.uiText(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w400,
                  color: AppColors.ink,
                ),
                decoration: InputDecoration(
                  hintText: l10n.smsPasteHint,
                  hintStyle: AppTheme.uiText(
                    fontSize: 14,
                    fontWeight: FontWeight.w400,
                    color: AppColors.muted,
                  ),
                  filled: true,
                  fillColor: AppColors.paperWhite,
                  contentPadding: const EdgeInsets.all(12),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: AppColors.border),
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
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: ElevatedButton(
                  key: const ValueKey('sms_paste_read_btn'),
                  onPressed: _parseNow,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.ink,
                    foregroundColor: AppColors.paperWhite,
                    elevation: 0,
                    shadowColor: Colors.transparent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: Text(
                    l10n.smsPasteReadButton,
                    style: AppTheme.uiText(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.paperWhite,
                    ),
                  ),
                ),
              ),
              if (_notFound) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.paperWhite,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.marginRed),
                  ),
                  child: Text(
                    l10n.smsPasteNoAmount,
                    key: const ValueKey('sms_paste_error'),
                    textAlign: TextAlign.center,
                    style: AppTheme.uiText(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.khoroch,
                    ),
                  ),
                ),
              ],
              if (parsed != null) ...[
                const SizedBox(height: 14),
                Container(
                  key: const ValueKey('sms_paste_preview'),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.paperWhite,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border, width: 1.2),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: parsed.type == EntryType.joma
                                  ? AppColors.joma
                                  : AppColors.khoroch,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              parsed.type == EntryType.joma
                                  ? l10n.typeJoma
                                  : l10n.typeKhoroch,
                              style: AppTheme.uiText(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.paperWhite,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Text(
                                BanglaFormatters.formatPaisa(
                                  parsed.amountPaisa,
                                  withSymbol: true,
                                  bangla: isBangla,
                                ),
                                style: AppTheme.ledgerText(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w700,
                                  color: parsed.type == EntryType.joma
                                      ? AppColors.joma
                                      : AppColors.khoroch,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (parsed.counterpartyNumber != null) ...[
                        const SizedBox(height: 8),
                        const Divider(height: 1, color: AppColors.ruleTan),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Text(
                              l10n.smsPasteNumberLabel,
                              style: AppTheme.uiText(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: AppColors.muted,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              parsed.counterpartyNumber!,
                              style: AppTheme.ledgerText(
                                fontSize: 15.5,
                                color: AppColors.ink,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: ElevatedButton(
                    key: const ValueKey('sms_paste_fill_btn'),
                    onPressed: () => Navigator.of(context).pop(parsed),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.maroon,
                      foregroundColor: AppColors.goldLight,
                      elevation: 0,
                      shadowColor: Colors.transparent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      l10n.smsPasteFillButton,
                      style: AppTheme.uiText(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.goldLight,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.ink : AppColors.paperWhite,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: selected ? AppColors.ink : AppColors.border,
              width: 1,
            ),
          ),
          child: Text(
            label,
            style: AppTheme.uiText(
              fontSize: 14,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? AppColors.paperWhite : AppColors.ink,
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/platform_capabilities.dart';
import '../../../core/services/text_share.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/bangla_formatters.dart';
import '../../../core/utils/date_key.dart';
import '../../../core/widgets/app_messenger.dart';
import '../../../core/widgets/bangla_keypad.dart';
import '../../../core/widgets/maroon_header.dart';
import '../../../core/widgets/segmented_toggle.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../ledger/domain/ledger_models.dart';
import '../domain/baki_models.dart';
import 'baki_providers.dart';

class BakiScreen extends ConsumerStatefulWidget {
  const BakiScreen({super.key});

  @override
  ConsumerState<BakiScreen> createState() => _BakiScreenState();
}

class _BakiScreenState extends ConsumerState<BakiScreen> {
  BakiFilter _filter = BakiFilter.all;
  String? _expandedPersonId;
  bool _hasUserInteractedWithExpansion = false;

  Future<void> _showPoliteReminderSheet(
    BuildContext context,
    BakiPerson person,
    bool isBangla,
  ) async {
    if (person.netBalancePaisa <= 0) return;
    final l10n = AppLocalizations.of(context);
    final formattedAmount = BanglaFormatters.formatPaisa(
      person.absBalancePaisa,
      withSymbol: true,
      bangla: isBangla,
    );
    final initialMessage = l10n.bakiPoliteReminderTemplate(
      person.name,
      formattedAmount,
    );
    final shareGateway = ref.read(textShareGatewayProvider);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => _PoliteReminderSheet(
        initialMessage: initialMessage,
        onShare: (message) async {
          final result = await shareGateway.shareText(message);
          if (result == TextShareResult.copiedToClipboard) {
            showAppSnackBar(l10n.bakiPoliteReminderCopied);
          }
          if (sheetCtx.mounted && Navigator.of(sheetCtx).canPop()) {
            Navigator.of(sheetCtx).pop();
          }
        },
      ),
    );
  }

  Future<void> _sendSmsReminder(
    BuildContext context,
    BakiPerson person,
    bool isBangla,
  ) async {
    if (!ref.read(platformCapabilitiesProvider).supportsSmsLauncher ||
        !person.hasPhone) {
      return;
    }
    final l10n = AppLocalizations.of(context);
    final amountText = BanglaFormatters.formatPaisa(
      person.absBalancePaisa,
      bangla: isBangla,
    );
    final body = l10n.bakiReminderSmsBody(person.name, amountText);
    final uri = Uri(
      scheme: 'sms',
      path: person.phone.trim(),
      query: 'body=${Uri.encodeComponent(body)}',
    );
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(l10n.bakiSmsError)));
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(l10n.bakiSmsError)));
      }
    }
  }

  Future<void> _showAddBakiSheet(BuildContext context) async {
    final user = ref.read(currentUserProvider);
    if (user == null) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _AddBakiSheet(
        onSave: ({
          required String name,
          required String phone,
          required String note,
          required String defaultTxnDesc,
          required int amountPaisa,
          required BakiDirection direction,
        }) {
          final today = ref.read(todayDateKeyProvider);
          ref.read(bakiRepositoryProvider).addPersonWithTxn(
            uid: user.uid,
            name: name,
            phone: phone,
            note: note,
            defaultTxnDescription: defaultTxnDesc,
            amountPaisa: amountPaisa,
            direction: direction,
            dateKey: today,
            now: ref.read(clockProvider)(),
          );
        },
      ),
    );
  }

  Future<void> _showAddMoreSheet(
    BuildContext context,
    BakiPerson person,
  ) async {
    final user = ref.read(currentUserProvider);
    if (user == null) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _AddMoreBakiSheet(
        person: person,
        onSave: ({required String description, required int amountPaisa}) {
          final isPabo = person.direction == BakiDirection.pabo;
          final today = ref.read(todayDateKeyProvider);
          ref.read(bakiRepositoryProvider).addTxnToPerson(
            uid: user.uid,
            person: person,
            amountPaisa: amountPaisa,
            deltaPaisa: isPabo ? amountPaisa : -amountPaisa,
            kind: isPabo ? BakiTxnKind.pabo : BakiTxnKind.debo,
            description: description,
            dateKey: today,
            now: ref.read(clockProvider)(),
          );
        },
      ),
    );
  }

  /// Keypad settle sheet (section 9) with "সব টাকা মিটিয়ে দিন" and overpay guard
  /// ("বাকির চেয়ে বেশি লেখা যাবে না").
  Future<void> _showSettleSheet(
    BuildContext context,
    BakiPerson person,
    bool isBangla,
  ) async {
    final l10n = AppLocalizations.of(context);
    final user = ref.read(currentUserProvider);
    if (user == null) return;

    final isPabo = person.direction == BakiDirection.pabo;
    var rawAmount = '';
    var alsoRecordInLedger = true;
    String? errorMsg;

    String paisaToRaw(int paisa) {
      final whole = paisa ~/ 100;
      final rem = paisa % 100;
      return rem == 0 ? '$whole' : '$whole.${rem.toString().padLeft(2, '0')}';
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final currentPaisa = BanglaFormatters.parseTakaToPaisa(rawAmount);
            final isOverpay = currentPaisa > person.absBalancePaisa;
            final shownError = isOverpay ? l10n.bakiOverpayError : errorMsg;
            final supportsPhysicalKeyboard = ref
                .read(platformCapabilitiesProvider)
                .supportsPhysicalKeyboardKeypad;

            void confirmSettle() {
              final paisa = BanglaFormatters.parseTakaToPaisa(rawAmount);
              if (paisa <= 0) {
                setSheetState(() => errorMsg = l10n.errorEnterAmount);
                return;
              }
              if (paisa > person.absBalancePaisa) {
                setSheetState(() => errorMsg = l10n.bakiOverpayError);
                return;
              }

              final today = ref.read(todayDateKeyProvider);
              final now = ref.read(clockProvider)();
              final delta = isPabo ? -paisa : paisa;
              final linkedEntry = alsoRecordInLedger
                  ? LedgerEntry(
                      id: '',
                      type: isPabo ? EntryType.joma : EntryType.khoroch,
                      amountPaisa: paisa,
                      description: isPabo
                          ? l10n.bakiSettleEntryDescPabo(person.name)
                          : l10n.bakiSettleEntryDescDebo(person.name),
                      category: null,
                      source: PaymentSource.cash,
                      date: today,
                      monthKey: DateKey.monthOf(today),
                      createdAt: now,
                    )
                  : null;

              ref.read(bakiRepositoryProvider).addTxnToPerson(
                uid: user.uid,
                person: person,
                amountPaisa: paisa,
                deltaPaisa: delta,
                kind: isPabo ? BakiTxnKind.received : BakiTxnKind.paid,
                description: isPabo
                    ? l10n.bakiSettleDefaultNotePabo
                    : l10n.bakiSettleDefaultNoteDebo,
                dateKey: today,
                now: now,
                linkedLedgerEntry: linkedEntry,
              );

              Navigator.of(ctx).pop();
            }

            return SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        l10n.bakiSettleTitle,
                        style: AppTheme.ledgerText(
                          fontSize: 22,
                          color: AppColors.maroon,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isPabo
                            ? l10n.bakiSettlePromptPabo(person.name)
                            : l10n.bakiSettlePromptDebo(person.name),
                        style: AppTheme.uiText(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w400,
                          color: AppColors.muted,
                        ),
                      ),
                      const SizedBox(height: 10),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          BanglaFormatters.formatRawAmountInput(
                            rawAmount,
                            bangla: isBangla,
                          ),
                          key: const ValueKey('settle_amount_display'),
                          textAlign: TextAlign.center,
                          style: AppTheme.ledgerText(
                            fontSize: 38,
                            fontWeight: FontWeight.w700,
                            color: isOverpay
                                ? AppColors.khoroch
                                : (isPabo ? AppColors.joma : AppColors.khoroch),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.center,
                        child: TextButton(
                          key: const ValueKey('settle_full_btn'),
                          onPressed: () {
                            setSheetState(() {
                              rawAmount = paisaToRaw(person.absBalancePaisa);
                              errorMsg = null;
                            });
                          },
                          style: TextButton.styleFrom(
                            minimumSize: const Size(44, 44),
                            foregroundColor: AppColors.ink,
                          ),
                          child: Text(
                            l10n.bakiSettleFullButton,
                            style: AppTheme.uiText(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                      ),
                      if (shownError != null) ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            shownError,
                            key: const ValueKey('settle_error_text'),
                            textAlign: TextAlign.center,
                            style: AppTheme.uiText(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.khoroch,
                            ),
                          ),
                        ),
                      ],
                      BanglaKeypad(
                        keyPrefix: 'settle_keypad',
                        buttonHeight: 46,
                        isBangla: isBangla,
                        backspaceTooltip: l10n.backspaceTooltip,
                        enablePhysicalKeyboard: supportsPhysicalKeyboard,
                        onDigit: (d) => setSheetState(() {
                          rawAmount = BanglaKeypad.appendDigit(rawAmount, d);
                          errorMsg = null;
                        }),
                        onDecimal: () => setSheetState(() {
                          rawAmount = BanglaKeypad.appendDecimal(rawAmount);
                          errorMsg = null;
                        }),
                        onBackspace: () => setSheetState(() {
                          rawAmount = BanglaKeypad.backspace(rawAmount);
                          errorMsg = null;
                        }),
                        onClear: () => setSheetState(() {
                          rawAmount = '';
                          errorMsg = null;
                        }),
                        onEnter: isOverpay ? null : confirmSettle,
                      ),
                      const SizedBox(height: 6),
                      CheckboxListTile(
                        value: alsoRecordInLedger,
                        onChanged: (v) =>
                            setSheetState(() => alsoRecordInLedger = v ?? true),
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        activeColor: AppColors.maroon,
                        title: Text(
                          l10n.bakiSettleAlsoRecordLedger,
                          style: AppTheme.uiText(
                            fontSize: 14,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 48),
                              child: OutlinedButton(
                                onPressed: () => Navigator.of(ctx).pop(),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.ink,
                                  side: const BorderSide(
                                    color: AppColors.border,
                                  ),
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
                                key: const ValueKey('settle_confirm_btn'),
                                onPressed: isOverpay ? null : confirmSettle,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.maroon,
                                  foregroundColor: AppColors.goldLight,
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                child: Text(
                                  l10n.bakiSettleConfirm,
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
          },
        );
      },
    );
  }

  /// Long-press menu (`সম্পাদনা`, `আর্কাইভ করুন`, `মুছে ফেলুন`).
  Future<void> _showPersonMenu(BuildContext context, BakiPerson person) async {
    final l10n = AppLocalizations.of(context);
    final user = ref.read(currentUserProvider);
    if (user == null) return;

    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 14, 12, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                child: Text(
                  person.name,
                  style: AppTheme.ledgerText(
                    fontSize: 20,
                    color: AppColors.maroon,
                  ),
                ),
              ),
              const Divider(height: 1, color: AppColors.ruleTan),
              ListTile(
                key: const ValueKey('baki_menu_edit'),
                leading: const Icon(Icons.edit_outlined, color: AppColors.ink),
                title: Text(
                  l10n.bakiMenuEdit,
                  style: AppTheme.uiText(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
                onTap: () => Navigator.of(ctx).pop('edit'),
              ),
              ListTile(
                key: const ValueKey('baki_menu_archive'),
                leading: const Icon(
                  Icons.archive_outlined,
                  color: AppColors.muted,
                ),
                title: Text(
                  l10n.bakiMenuArchive,
                  style: AppTheme.uiText(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
                onTap: () => Navigator.of(ctx).pop('archive'),
              ),
              ListTile(
                key: const ValueKey('baki_menu_delete'),
                leading: const Icon(
                  Icons.delete_outline,
                  color: AppColors.khoroch,
                ),
                title: Text(
                  l10n.bakiMenuDelete,
                  style: AppTheme.uiText(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.khoroch,
                  ),
                ),
                onTap: () => Navigator.of(ctx).pop('delete'),
              ),
            ],
          ),
        ),
      ),
    );

    if (!context.mounted || action == null) return;

    if (action == 'edit') {
      await _showEditPersonSheet(context, person);
    } else if (action == 'archive') {
      ref
          .read(bakiRepositoryProvider)
          .archivePerson(uid: user.uid, personId: person.id);
      if (context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(l10n.bakiArchivedMessage(person.name))),
          );
      }
    } else if (action == 'delete') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dlgCtx) => AlertDialog(
          backgroundColor: AppColors.paperWhite,
          title: Text(
            l10n.bakiDeleteConfirmTitle(person.name),
            style: AppTheme.ledgerText(fontSize: 20, color: AppColors.maroon),
          ),
          content: Text(
            l10n.bakiDeleteConfirmBody,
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
              key: const ValueKey('baki_delete_confirm_btn'),
              onPressed: () => Navigator.of(dlgCtx).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.khoroch,
                foregroundColor: AppColors.paperWhite,
              ),
              child: Text(l10n.bakiMenuDelete),
            ),
          ],
        ),
      );
      if (confirmed == true) {
        await ref
            .read(bakiRepositoryProvider)
            .deletePerson(uid: user.uid, personId: person.id);
      }
    }
  }

  Future<void> _showEditPersonSheet(
    BuildContext context,
    BakiPerson person,
  ) async {
    final user = ref.read(currentUserProvider);
    if (user == null) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _EditPersonSheet(
        person: person,
        onSave: ({
          required String name,
          required String phone,
          required String note,
        }) {
          ref.read(bakiRepositoryProvider).updatePerson(
            uid: user.uid,
            person: person,
            name: name,
            phone: phone,
            note: note,
          );
        },
      ),
    );
  }

  Future<bool> _confirmDeleteTxn(
    BuildContext context,
    BakiPerson person,
    BakiTxn txn,
  ) async {
    final l10n = AppLocalizations.of(context);
    final user = ref.read(currentUserProvider);
    if (user == null) return false;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        backgroundColor: AppColors.paperWhite,
        title: Text(
          l10n.bakiTxnDeleteConfirmTitle,
          style: AppTheme.ledgerText(fontSize: 20, color: AppColors.maroon),
        ),
        content: Text(
          txn.hasLinkedLedgerEntry
              ? l10n.bakiTxnDeleteConfirmLinkedBody
              : l10n.bakiTxnDeleteConfirmBody,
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
            key: const ValueKey('baki_txn_delete_confirm_btn'),
            onPressed: () => Navigator.of(dlgCtx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.khoroch,
              foregroundColor: AppColors.paperWhite,
            ),
            child: Text(l10n.bakiMenuDelete),
          ),
        ],
      ),
    );
    if (confirmed != true) return false;
    ref
        .read(bakiRepositoryProvider)
        .deleteTxn(uid: user.uid, person: person, txn: txn);
    return true;
  }

  Future<void> _showEditTxnSheet(
    BuildContext context,
    BakiPerson person,
    BakiTxn txn,
  ) async {
    final user = ref.read(currentUserProvider);
    if (user == null) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _EditBakiTxnSheet(
        txn: txn,
        onSave: ({required String description, required int amountPaisa}) {
          ref.read(bakiRepositoryProvider).updateTxn(
            uid: user.uid,
            person: person,
            previous: txn,
            newAmountPaisa: amountPaisa,
            newDescription: description,
          );
        },
      ),
    );
  }

  Future<void> _showTxnMenu(
    BuildContext context,
    BakiPerson person,
    BakiTxn txn,
  ) async {
    final l10n = AppLocalizations.of(context);
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 14, 12, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                child: Text(
                  txn.description,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.ledgerText(
                    fontSize: 19,
                    color: AppColors.maroon,
                  ),
                ),
              ),
              const Divider(height: 1, color: AppColors.ruleTan),
              ListTile(
                key: const ValueKey('baki_txn_menu_edit'),
                leading: const Icon(Icons.edit_outlined, color: AppColors.ink),
                title: Text(
                  l10n.bakiMenuEdit,
                  style: AppTheme.uiText(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
                onTap: () => Navigator.of(ctx).pop('edit'),
              ),
              ListTile(
                key: const ValueKey('baki_txn_menu_delete'),
                leading: const Icon(
                  Icons.delete_outline,
                  color: AppColors.khoroch,
                ),
                title: Text(
                  l10n.bakiMenuDelete,
                  style: AppTheme.uiText(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.khoroch,
                  ),
                ),
                onTap: () => Navigator.of(ctx).pop('delete'),
              ),
            ],
          ),
        ),
      ),
    );

    if (!context.mounted || action == null) return;
    if (action == 'edit') {
      await _showEditTxnSheet(context, person, txn);
    } else if (action == 'delete') {
      await _confirmDeleteTxn(context, person, txn);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isBangla = Localizations.localeOf(context).languageCode == 'bn';
    final todayKey = ref.watch(todayDateKeyProvider);
    final peopleAsync = ref.watch(bakiPeopleProvider);
    final totals = ref.watch(bakiTotalsProvider);

    final netLine = totals.netPaisa > 0
        ? l10n.bakiNetMoreReceive(
            BanglaFormatters.formatPaisa(totals.netPaisa, bangla: isBangla),
          )
        : totals.netPaisa < 0
        ? l10n.bakiNetMorePay(
            BanglaFormatters.formatPaisa(
              totals.netPaisa.abs(),
              bangla: isBangla,
            ),
          )
        : l10n.bakiNetBalanced;

    return Scaffold(
      backgroundColor: AppColors.paper,
      body: Column(
        children: [
          MaroonHeader(
            title: l10n.bakiTitle,
            subtitle: l10n.bakiSubtitle,
            trailing: Semantics(
              button: true,
              label: l10n.addBakiTooltip,
              child: Material(
                color: Colors.transparent,
                shape: const CircleBorder(),
                child: InkWell(
                  key: const ValueKey('baki_add_button'),
                  onTap: () => _showAddBakiSheet(context),
                  customBorder: const CircleBorder(),
                  child: Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.maroonDark.withValues(alpha: 0.6),
                      border: Border.all(color: AppColors.gold, width: 1.2),
                    ),
                    child: const Icon(
                      Icons.add,
                      color: AppColors.gold,
                      size: 24,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: peopleAsync.when(
              loading: () => const Center(
                child: CircularProgressIndicator(color: AppColors.maroon),
              ),
              error: (_, _) => Center(
                child: Text(
                  l10n.genericError,
                  style: AppTheme.uiText(color: AppColors.khoroch),
                ),
              ),
              data: (people) {
                final filtered = BakiCalculator.filterPeople(people, _filter);
                final settled = _filter == BakiFilter.all
                    ? people
                          .where((p) => !p.archived && p.isSettled)
                          .toList()
                    : const <BakiPerson>[];

                final effectiveExpandedId = _hasUserInteractedWithExpansion
                    ? _expandedPersonId
                    : (filtered.isNotEmpty ? filtered.first.id : null);

                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  children: [
                    // Summary cards: মোট পাবো & মোট দেবো
                    Row(
                      children: [
                        Expanded(
                          child: _SummaryCard(
                            label: l10n.bakiTotalPabo,
                            amount: BanglaFormatters.formatPaisa(
                              totals.totalPaboPaisa,
                              withSymbol: true,
                              bangla: isBangla,
                            ),
                            amountColor: AppColors.joma,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _SummaryCard(
                            label: l10n.bakiTotalDebo,
                            amount: BanglaFormatters.formatPaisa(
                              totals.totalDeboPaisa,
                              withSymbol: true,
                              bangla: isBangla,
                            ),
                            amountColor: AppColors.khoroch,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      netLine,
                      textAlign: TextAlign.center,
                      style: AppTheme.uiText(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: AppColors.muted,
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Filter toggle: সবাই | পাবো | দেবো
                    SegmentedToggle<BakiFilter>(
                      borderRadius: 10,
                      fontSize: 14.5,
                      selected: _filter,
                      options: [
                        SegmentedOption(
                          value: BakiFilter.all,
                          label: l10n.bakiFilterAll,
                        ),
                        SegmentedOption(
                          value: BakiFilter.pabo,
                          label: l10n.bakiFilterPabo,
                        ),
                        SegmentedOption(
                          value: BakiFilter.debo,
                          label: l10n.bakiFilterDebo,
                        ),
                      ],
                      onChanged: (next) => setState(() => _filter = next),
                    ),
                    const SizedBox(height: 12),

                    if (filtered.isEmpty && settled.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 28),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 20,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.paperWhite,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppColors.border,
                              width: 1,
                            ),
                          ),
                          child: Text(
                            l10n.bakiEmptyState,
                            textAlign: TextAlign.center,
                            style: AppTheme.ledgerText(
                              fontSize: 16.5,
                              color: AppColors.muted,
                            ),
                          ),
                        ),
                      )
                    else ...[
                      for (var i = 0; i < filtered.length; i++) ...[
                        if (i > 0) const SizedBox(height: 10),
                        _BakiPersonCard(
                          person: filtered[i],
                          palette: AppColors
                              .avatarPalettes[i % AppColors.avatarPalettes.length],
                          todayKey: todayKey,
                          isBangla: isBangla,
                          expanded: filtered[i].id == effectiveExpandedId,
                          onToggleExpand: () {
                            setState(() {
                              _hasUserInteractedWithExpansion = true;
                              _expandedPersonId =
                                  effectiveExpandedId == filtered[i].id
                                  ? null
                                  : filtered[i].id;
                            });
                          },
                          onLongPress: () =>
                              _showPersonMenu(context, filtered[i]),
                          onSendReminder: () =>
                              _sendSmsReminder(context, filtered[i], isBangla),
                          onPoliteReminder: () => _showPoliteReminderSheet(
                            context,
                            filtered[i],
                            isBangla,
                          ),
                          onAddMore: () =>
                              _showAddMoreSheet(context, filtered[i]),
                          onSettle: () =>
                              _showSettleSheet(context, filtered[i], isBangla),
                          onLongPressTxn: (txn) =>
                              _showTxnMenu(context, filtered[i], txn),
                          onConfirmDeleteTxn: (txn) =>
                              _confirmDeleteTxn(context, filtered[i], txn),
                        ),
                      ],
                      if (settled.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        for (var i = 0; i < settled.length; i++) ...[
                          if (i > 0) const SizedBox(height: 8),
                          _SettledPersonCard(
                            person: settled[i],
                            isBangla: isBangla,
                            onLongPress: () =>
                                _showPersonMenu(context, settled[i]),
                            onAddMore: () =>
                                _showAddMoreSheet(context, settled[i]),
                          ),
                        ],
                      ],
                    ],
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

class _AddBakiSheet extends StatefulWidget {
  const _AddBakiSheet({required this.onSave});

  final void Function({
    required String name,
    required String phone,
    required String note,
    required String defaultTxnDesc,
    required int amountPaisa,
    required BakiDirection direction,
  })
  onSave;

  @override
  State<_AddBakiSheet> createState() => _AddBakiSheetState();
}

class _AddBakiSheetState extends State<_AddBakiSheet> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  BakiDirection _direction = BakiDirection.pabo;
  String? _errorMsg;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _noteCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          18,
          20,
          MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.bakiAddTitle,
              style: AppTheme.ledgerText(fontSize: 22, color: AppColors.maroon),
            ),
            const SizedBox(height: 14),
            SegmentedToggle<BakiDirection>(
              borderRadius: 10,
              fontSize: 14.5,
              selected: _direction,
              options: [
                SegmentedOption(
                  value: BakiDirection.pabo,
                  label: l10n.bakiTagPabo,
                  activeColor: AppColors.joma,
                ),
                SegmentedOption(
                  value: BakiDirection.debo,
                  label: l10n.bakiTagDebo,
                  activeColor: AppColors.khoroch,
                ),
              ],
              onChanged: (d) => setState(() => _direction = d),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('baki_add_name'),
              controller: _nameCtrl,
              maxLength: 120,
              buildCounter:
                  (
                    _, {
                    required currentLength,
                    required isFocused,
                    required maxLength,
                  }) => null,
              textInputAction: TextInputAction.next,
              style: AppTheme.ledgerText(fontSize: 17, color: AppColors.ink),
              decoration: InputDecoration(
                labelText: l10n.bakiPersonNameLabel,
                hintText: l10n.bakiPersonNameHint,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('baki_add_phone'),
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              style: AppTheme.uiText(fontSize: 15, color: AppColors.ink),
              decoration: InputDecoration(
                labelText: l10n.bakiPhoneLabel,
                hintText: l10n.bakiPhoneHint,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('baki_add_note'),
              controller: _noteCtrl,
              maxLength: 200,
              buildCounter:
                  (
                    _, {
                    required currentLength,
                    required isFocused,
                    required maxLength,
                  }) => null,
              textInputAction: TextInputAction.next,
              style: AppTheme.ledgerText(fontSize: 17, color: AppColors.ink),
              decoration: InputDecoration(
                labelText: l10n.bakiNoteLabel,
                hintText: l10n.bakiNoteHint,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('baki_add_amount'),
              controller: _amountCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              textInputAction: TextInputAction.done,
              style: AppTheme.ledgerText(fontSize: 20, color: AppColors.ink),
              decoration: InputDecoration(
                labelText: l10n.amountLabel,
                prefixText: '৳ ',
              ),
            ),
            if (_errorMsg != null) ...[
              const SizedBox(height: 10),
              Text(
                _errorMsg!,
                style: AppTheme.uiText(fontSize: 13, color: AppColors.khoroch),
              ),
            ],
            const SizedBox(height: 18),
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
                      key: const ValueKey('baki_add_save'),
                      onPressed: () {
                        final name = _nameCtrl.text.trim();
                        final note = _noteCtrl.text.trim();
                        final paisa = BanglaFormatters.parseTakaToPaisa(
                          _amountCtrl.text,
                        );
                        if (name.isEmpty) {
                          setState(() => _errorMsg = l10n.bakiPersonNameLabel);
                          return;
                        }
                        if (paisa <= 0) {
                          setState(() => _errorMsg = l10n.errorEnterAmount);
                          return;
                        }
                        widget.onSave(
                          name: name,
                          phone: _phoneCtrl.text.trim(),
                          note: note,
                          defaultTxnDesc: _direction == BakiDirection.pabo
                              ? l10n.bakiTagPabo
                              : l10n.bakiTagDebo,
                          amountPaisa: paisa,
                          direction: _direction,
                        );
                        Navigator.of(context).pop();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.maroon,
                        foregroundColor: AppColors.goldLight,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: Text(
                        l10n.bakiSaveButton,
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

class _AddMoreBakiSheet extends StatefulWidget {
  const _AddMoreBakiSheet({required this.person, required this.onSave});

  final BakiPerson person;
  final void Function({required String description, required int amountPaisa})
  onSave;

  @override
  State<_AddMoreBakiSheet> createState() => _AddMoreBakiSheetState();
}

class _AddMoreBakiSheetState extends State<_AddMoreBakiSheet> {
  final _noteCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  String? _errorMsg;

  @override
  void dispose() {
    _noteCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          18,
          20,
          MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.bakiAddMoreTitle(widget.person.name),
              style: AppTheme.ledgerText(fontSize: 21, color: AppColors.maroon),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _noteCtrl,
              maxLength: 200,
              buildCounter:
                  (
                    _, {
                    required currentLength,
                    required isFocused,
                    required maxLength,
                  }) => null,
              textInputAction: TextInputAction.next,
              style: AppTheme.ledgerText(fontSize: 17, color: AppColors.ink),
              decoration: InputDecoration(
                labelText: l10n.bakiNoteLabel,
                hintText: l10n.bakiNoteHint,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _amountCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              textInputAction: TextInputAction.done,
              style: AppTheme.ledgerText(fontSize: 20, color: AppColors.ink),
              decoration: InputDecoration(
                labelText: l10n.amountLabel,
                prefixText: '৳ ',
              ),
            ),
            if (_errorMsg != null) ...[
              const SizedBox(height: 10),
              Text(
                _errorMsg!,
                style: AppTheme.uiText(fontSize: 13, color: AppColors.khoroch),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(l10n.bakiCancelButton),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: ElevatedButton(
                      onPressed: () {
                        final paisa = BanglaFormatters.parseTakaToPaisa(
                          _amountCtrl.text,
                        );
                        if (paisa <= 0) {
                          setState(() => _errorMsg = l10n.errorEnterAmount);
                          return;
                        }
                        final note = _noteCtrl.text.trim();
                        widget.onSave(
                          description: note.isEmpty ? l10n.bakiAddMore : note,
                          amountPaisa: paisa,
                        );
                        Navigator.of(context).pop();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.maroon,
                        foregroundColor: AppColors.goldLight,
                        elevation: 0,
                      ),
                      child: Text(l10n.bakiSaveButton),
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

class _EditPersonSheet extends StatefulWidget {
  const _EditPersonSheet({required this.person, required this.onSave});

  final BakiPerson person;
  final void Function({
    required String name,
    required String phone,
    required String note,
  })
  onSave;

  @override
  State<_EditPersonSheet> createState() => _EditPersonSheetState();
}

class _EditPersonSheetState extends State<_EditPersonSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _noteCtrl;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.person.name);
    _phoneCtrl = TextEditingController(text: widget.person.phone);
    _noteCtrl = TextEditingController(text: widget.person.note);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          18,
          20,
          MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.bakiEditPersonTitle,
              style: AppTheme.ledgerText(fontSize: 22, color: AppColors.maroon),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('baki_edit_name'),
              controller: _nameCtrl,
              maxLength: 120,
              buildCounter:
                  (
                    _, {
                    required currentLength,
                    required isFocused,
                    required maxLength,
                  }) => null,
              textInputAction: TextInputAction.next,
              style: AppTheme.ledgerText(fontSize: 17, color: AppColors.ink),
              decoration: InputDecoration(labelText: l10n.bakiPersonNameLabel),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('baki_edit_phone'),
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              style: AppTheme.uiText(fontSize: 15, color: AppColors.ink),
              decoration: InputDecoration(
                labelText: l10n.bakiPhoneLabel,
                hintText: l10n.bakiPhoneHint,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('baki_edit_note'),
              controller: _noteCtrl,
              maxLength: 200,
              buildCounter:
                  (
                    _, {
                    required currentLength,
                    required isFocused,
                    required maxLength,
                  }) => null,
              textInputAction: TextInputAction.done,
              style: AppTheme.ledgerText(fontSize: 17, color: AppColors.ink),
              decoration: InputDecoration(labelText: l10n.bakiNoteLabel),
            ),
            if (_errorMsg != null) ...[
              const SizedBox(height: 8),
              Text(
                _errorMsg!,
                style: AppTheme.uiText(fontSize: 13, color: AppColors.khoroch),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(l10n.bakiCancelButton),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: ElevatedButton(
                      key: const ValueKey('baki_edit_save'),
                      onPressed: () {
                        final name = _nameCtrl.text.trim();
                        if (name.isEmpty) {
                          setState(() => _errorMsg = l10n.bakiPersonNameLabel);
                          return;
                        }
                        widget.onSave(
                          name: name,
                          phone: _phoneCtrl.text.trim(),
                          note: _noteCtrl.text.trim(),
                        );
                        Navigator.of(context).pop();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.maroon,
                        foregroundColor: AppColors.goldLight,
                        elevation: 0,
                      ),
                      child: Text(l10n.bakiSaveButton),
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

class _EditBakiTxnSheet extends StatefulWidget {
  const _EditBakiTxnSheet({required this.txn, required this.onSave});

  final BakiTxn txn;
  final void Function({required String description, required int amountPaisa})
  onSave;

  @override
  State<_EditBakiTxnSheet> createState() => _EditBakiTxnSheetState();
}

class _EditBakiTxnSheetState extends State<_EditBakiTxnSheet> {
  late final TextEditingController _descCtrl;
  late final TextEditingController _amountCtrl;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _descCtrl = TextEditingController(text: widget.txn.description);
    final whole = widget.txn.amountPaisa ~/ 100;
    final rem = widget.txn.amountPaisa % 100;
    _amountCtrl = TextEditingController(
      text: rem == 0 ? '$whole' : '$whole.${rem.toString().padLeft(2, '0')}',
    );
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          18,
          20,
          MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.bakiTxnEditTitle,
              style: AppTheme.ledgerText(fontSize: 21, color: AppColors.maroon),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('baki_txn_edit_desc'),
              controller: _descCtrl,
              maxLength: 200,
              buildCounter:
                  (
                    _, {
                    required currentLength,
                    required isFocused,
                    required maxLength,
                  }) => null,
              textInputAction: TextInputAction.next,
              style: AppTheme.ledgerText(fontSize: 17, color: AppColors.ink),
              decoration: InputDecoration(labelText: l10n.bakiNoteLabel),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('baki_txn_edit_amount'),
              controller: _amountCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              textInputAction: TextInputAction.done,
              style: AppTheme.ledgerText(fontSize: 20, color: AppColors.ink),
              decoration: InputDecoration(
                labelText: l10n.amountLabel,
                prefixText: '৳ ',
              ),
            ),
            if (_errorMsg != null) ...[
              const SizedBox(height: 8),
              Text(
                _errorMsg!,
                style: AppTheme.uiText(fontSize: 13, color: AppColors.khoroch),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(l10n.bakiCancelButton),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: ElevatedButton(
                      key: const ValueKey('baki_txn_edit_save'),
                      onPressed: () {
                        final desc = _descCtrl.text.trim();
                        final paisa = BanglaFormatters.parseTakaToPaisa(
                          _amountCtrl.text,
                        );
                        if (desc.isEmpty) {
                          setState(() => _errorMsg = l10n.errorEnterDescription);
                          return;
                        }
                        if (paisa <= 0) {
                          setState(() => _errorMsg = l10n.errorEnterAmount);
                          return;
                        }
                        widget.onSave(description: desc, amountPaisa: paisa);
                        Navigator.of(context).pop();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.maroon,
                        foregroundColor: AppColors.goldLight,
                        elevation: 0,
                      ),
                      child: Text(l10n.bakiSaveButton),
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

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.label,
    required this.amount,
    required this.amountColor,
  });

  final String label;
  final String amount;
  final Color amountColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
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
    );
  }
}

class _SettledPersonCard extends StatelessWidget {
  const _SettledPersonCard({
    required this.person,
    required this.isBangla,
    required this.onLongPress,
    required this.onAddMore,
  });

  final BakiPerson person;
  final bool isBangla;
  final VoidCallback onLongPress;
  final VoidCallback onAddMore;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final trimmedName = person.name.trim();
    final monogram = trimmedName.isEmpty ? '?' : trimmedName.characters.first;

    return Container(
      key: ValueKey('baki_settled_card_${person.id}'),
      decoration: BoxDecoration(
        color: AppColors.paperCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border, width: 1),
      ),
      child: InkWell(
        onTap: onAddMore,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: AppColors.paperDark,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  monogram,
                  style: AppTheme.uiText(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.muted,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      person.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.uiText(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.muted,
                      ),
                    ),
                    Text(
                      l10n.bakiSettledLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.uiText(
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                BanglaFormatters.formatPaisa(
                  0,
                  withSymbol: true,
                  bangla: isBangla,
                ),
                style: AppTheme.ledgerText(
                  fontSize: 18,
                  color: AppColors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BakiPersonCard extends ConsumerWidget {
  const _BakiPersonCard({
    required this.person,
    required this.palette,
    required this.todayKey,
    required this.isBangla,
    required this.expanded,
    required this.onToggleExpand,
    required this.onLongPress,
    required this.onSendReminder,
    required this.onPoliteReminder,
    required this.onAddMore,
    required this.onSettle,
    required this.onLongPressTxn,
    required this.onConfirmDeleteTxn,
  });

  final BakiPerson person;
  final ({Color bg, Color fg}) palette;
  final String todayKey;
  final bool isBangla;
  final bool expanded;
  final VoidCallback onToggleExpand;
  final VoidCallback onLongPress;
  final VoidCallback onSendReminder;
  final VoidCallback onPoliteReminder;
  final VoidCallback onAddMore;
  final VoidCallback onSettle;
  final ValueChanged<BakiTxn> onLongPressTxn;
  final Future<bool> Function(BakiTxn txn) onConfirmDeleteTxn;

  String _subtitle(AppLocalizations l10n) {
    final prefix = person.note.isNotEmpty
        ? person.note
        : (person.direction == BakiDirection.pabo
              ? l10n.bakiTagPabo
              : l10n.bakiTagDebo);
    if (person.isOngoing) {
      return '$prefix · ${l10n.bakiOngoing}';
    }
    if (person.firstTxnDate.isNotEmpty &&
        person.lastTxnDate.isNotEmpty &&
        person.firstTxnDate != person.lastTxnDate) {
      final days = DateKey.daysBetween(person.firstTxnDate, todayKey);
      if (days > 0) {
        return '$prefix · ${l10n.bakiDaysAgo(BanglaFormatters.formatInt(days, bangla: isBangla))}';
      }
    }
    if (person.firstTxnDate.isNotEmpty) {
      return '$prefix · ${BanglaFormatters.formatDayMonth(person.firstTxnDate, bangla: isBangla)}';
    }
    return prefix;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isPabo = person.direction == BakiDirection.pabo;
    final amountColor = isPabo ? AppColors.joma : AppColors.khoroch;
    final trimmedName = person.name.trim();
    final monogram = trimmedName.isEmpty ? '?' : trimmedName.characters.first;

    final supportsSms = ref.watch(platformCapabilitiesProvider).supportsSmsLauncher;
    final txnsAsync = expanded
        ? ref.watch(bakiPersonTxnsProvider(person.id))
        : null;

    return Container(
      key: ValueKey('baki_card_${person.id}'),
      decoration: BoxDecoration(
        color: AppColors.paperWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: expanded ? AppColors.ink : AppColors.border,
          width: expanded ? 1.2 : 1,
        ),
      ),
      child: Column(
        children: [
          InkWell(
            onTap: onToggleExpand,
            onLongPress: onLongPress,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: palette.bg,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      monogram,
                      style: AppTheme.uiText(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: palette.fg,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          person.name,
                          style: AppTheme.uiText(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _subtitle(l10n),
                          style: AppTheme.uiText(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w400,
                            color: AppColors.muted,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 132),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Text(
                            BanglaFormatters.formatPaisa(
                              person.absBalancePaisa,
                              withSymbol: true,
                              bangla: isBangla,
                            ),
                            style: AppTheme.ledgerText(
                              fontSize: 20,
                              fontWeight: FontWeight.w400,
                              color: amountColor,
                            ),
                          ),
                        ),
                        Text(
                          isPabo ? l10n.bakiTagPabo : l10n.bakiTagDebo,
                          style: AppTheme.uiText(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (expanded) ...[
            const Divider(height: 1, thickness: 1, color: AppColors.ruleTan),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: Column(
                children: [
                  if (txnsAsync != null)
                    txnsAsync.when(
                      loading: () => const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.maroon,
                          ),
                        ),
                      ),
                      error: (_, _) => const SizedBox.shrink(),
                      data: (txns) => Column(
                        children: [
                          for (final txn in txns)
                            Dismissible(
                              key: ValueKey('baki_txn_dismiss_${txn.id}'),
                              direction: DismissDirection.endToStart,
                              confirmDismiss: (_) => onConfirmDeleteTxn(txn),
                              background: Container(
                                color: AppColors.khoroch,
                                alignment: Alignment.centerRight,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                                child: const Icon(
                                  Icons.delete_outline,
                                  color: AppColors.paperWhite,
                                  size: 18,
                                ),
                              ),
                              child: InkWell(
                                key: ValueKey('baki_txn_${txn.id}'),
                                onLongPress: () => onLongPressTxn(txn),
                                borderRadius: BorderRadius.circular(6),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 6,
                                  ),
                                  child: Row(
                                    children: [
                                      ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          minWidth: 74,
                                          maxWidth: 96,
                                        ),
                                        child: Text(
                                          BanglaFormatters.formatDayMonth(
                                            txn.date,
                                            bangla: isBangla,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTheme.uiText(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w400,
                                            color: AppColors.muted,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          txn.description,
                                          style: AppTheme.ledgerText(
                                            fontSize: 15.5,
                                            color: AppColors.ink,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: 100,
                                        ),
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerRight,
                                          child: Text(
                                            BanglaFormatters.formatPaisa(
                                              txn.amountPaisa,
                                              bangla: isBangla,
                                            ),
                                            style: AppTheme.ledgerText(
                                              fontSize: 15.5,
                                              color: txn.deltaPaisa >= 0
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
                            ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      if (!isPabo || supportsSms) ...[
                        Expanded(
                          child: isPabo
                              ? Tooltip(
                                  message: person.hasPhone
                                      ? l10n.bakiSendReminder
                                      : l10n.bakiNoPhoneTooltip,
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      minHeight: 48,
                                    ),
                                    child: OutlinedButton.icon(
                                      key: ValueKey('baki_tagada_${person.id}'),
                                      onPressed: person.hasPhone
                                          ? onSendReminder
                                          : null,
                                      style: OutlinedButton.styleFrom(
                                        backgroundColor: AppColors.paperWhite,
                                        foregroundColor: AppColors.ink,
                                        disabledForegroundColor: AppColors.muted
                                            .withValues(alpha: 0.45),
                                        side: BorderSide(
                                          color: person.hasPhone
                                              ? AppColors.ink
                                              : AppColors.border,
                                          width: 1.2,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 8,
                                        ),
                                      ),
                                      icon: const Icon(
                                        Icons.chat_bubble_outline_rounded,
                                        size: 16,
                                      ),
                                      label: Text(
                                        l10n.bakiSendReminder,
                                        style: AppTheme.uiText(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w600,
                                          color: person.hasPhone
                                              ? AppColors.ink
                                              : AppColors.muted.withValues(
                                                  alpha: 0.55,
                                                ),
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                                )
                              : ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minHeight: 48,
                                  ),
                                  child: OutlinedButton.icon(
                                    key: ValueKey('baki_add_more_${person.id}'),
                                    onPressed: onAddMore,
                                    style: OutlinedButton.styleFrom(
                                      backgroundColor: AppColors.paperWhite,
                                      foregroundColor: AppColors.ink,
                                      side: const BorderSide(
                                        color: AppColors.ink,
                                        width: 1.2,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 8,
                                      ),
                                    ),
                                    icon: const Icon(Icons.add, size: 17),
                                    label: Text(
                                      l10n.bakiAddMore,
                                      style: AppTheme.uiText(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.ink,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 48),
                          child: ElevatedButton(
                            key: ValueKey('baki_settle_${person.id}'),
                            onPressed: onSettle,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.maroon,
                              foregroundColor: AppColors.goldLight,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 8,
                              ),
                            ),
                            child: Text(
                              isPabo
                                  ? l10n.bakiMoneyReceived
                                  : l10n.bakiMoneyPaid,
                              style: AppTheme.uiText(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: AppColors.goldLight,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (person.netBalancePaisa > 0) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: OutlinedButton.icon(
                          key: ValueKey('baki_polite_reminder_${person.id}'),
                          onPressed: onPoliteReminder,
                          style: OutlinedButton.styleFrom(
                            backgroundColor: AppColors.paperWhite,
                            foregroundColor: AppColors.ink,
                            side: const BorderSide(
                              color: AppColors.ink,
                              width: 1.2,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                          icon: const Icon(Icons.share_outlined, size: 17),
                          label: Text(
                            l10n.bakiPoliteReminderButton,
                            style: AppTheme.uiText(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.ink,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Editable polite reminder sheet shown ONLY for people who owe the user.
/// Never stores, persists, or logs the reminder message.
class _PoliteReminderSheet extends StatefulWidget {
  const _PoliteReminderSheet({
    required this.initialMessage,
    required this.onShare,
  });

  final String initialMessage;
  final Future<void> Function(String message) onShare;

  @override
  State<_PoliteReminderSheet> createState() => _PoliteReminderSheetState();
}

class _PoliteReminderSheetState extends State<_PoliteReminderSheet> {
  late final TextEditingController _msgCtrl;
  bool _sharing = false;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _msgCtrl = TextEditingController(text: widget.initialMessage);
  }

  @override
  void dispose() {
    _msgCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final trimmed = _msgCtrl.text.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _errorMsg = AppLocalizations.of(context).bakiPoliteReminderEmptyError;
      });
      return;
    }
    setState(() {
      _sharing = true;
      _errorMsg = null;
    });
    try {
      await widget.onShare(trimmed);
    } finally {
      if (mounted) {
        setState(() => _sharing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SafeArea(
      key: const ValueKey('baki_polite_reminder_sheet'),
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          12,
          20,
          MediaQuery.of(context).viewInsets.bottom + 20,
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
              const SizedBox(height: 14),
              Text(
                l10n.bakiPoliteReminderTitle,
                style: AppTheme.ledgerText(
                  fontSize: 21,
                  color: AppColors.maroon,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('baki_reminder_message_field'),
                controller: _msgCtrl,
                maxLines: 5,
                minLines: 3,
                style: AppTheme.ledgerText(fontSize: 16, color: AppColors.ink),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: AppColors.paperWhite,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(
                      color: AppColors.ink,
                      width: 1.4,
                    ),
                  ),
                ),
                onChanged: (_) {
                  if (_errorMsg != null) setState(() => _errorMsg = null);
                },
              ),
              const SizedBox(height: 8),
              Text(
                l10n.bakiPoliteReminderHelper,
                style: AppTheme.uiText(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w400,
                  color: AppColors.muted,
                ),
              ),
              if (_errorMsg != null) ...[
                const SizedBox(height: 8),
                Text(
                  _errorMsg!,
                  style: AppTheme.uiText(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.khoroch,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const ValueKey('baki_reminder_cancel_btn'),
                      onPressed: _sharing
                          ? null
                          : () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        foregroundColor: AppColors.ink,
                        side: const BorderSide(color: AppColors.border),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: Text(l10n.bakiCancelButton),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      key: const ValueKey('baki_reminder_share_btn'),
                      onPressed: _sharing ? null : _submit,
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        backgroundColor: AppColors.maroon,
                        foregroundColor: AppColors.goldLight,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: const Icon(Icons.share_outlined, size: 18),
                      label: Text(
                        l10n.bakiPoliteReminderShareButton,
                        style: AppTheme.uiText(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.goldLight,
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

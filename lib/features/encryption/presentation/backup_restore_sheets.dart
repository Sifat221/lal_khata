import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/bangla_formatters.dart';
import '../../../core/widgets/app_messenger.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/presentation/auth_providers.dart';
import '../data/backup_export.dart';
import '../data/backup_file_picker.dart';
import '../data/backup_models.dart';
import '../data/backup_restore_service.dart';

String localizeBackupValidationError(
  AppLocalizations l10n,
  BackupValidationErrorCode code,
) {
  return switch (code) {
    BackupValidationErrorCode.fileTooLarge ||
    BackupValidationErrorCode.tooManyRecords => l10n.restoreErrTooLarge,
    BackupValidationErrorCode.unsupportedFormatOrVersion =>
      l10n.restoreErrUnsupportedVersion,
    BackupValidationErrorCode.invalidAmount => l10n.restoreErrInvalidAmount,
    BackupValidationErrorCode.invalidDate => l10n.restoreErrInvalidDate,
    BackupValidationErrorCode.brokenReference => l10n.restoreErrBrokenReference,
    BackupValidationErrorCode.emptyFile ||
    BackupValidationErrorCode.invalidJson ||
    BackupValidationErrorCode.invalidFieldType ||
    BackupValidationErrorCode.duplicateId => l10n.restoreErrInvalidFile,
  };
}

/// Shows the warning confirmation dialog and downloads/saves the user's
/// plaintext JSON backup on Android and Web.
Future<void> showBackupDownloadFlow(
  BuildContext context,
  WidgetRef ref,
) async {
  final l10n = AppLocalizations.of(context);
  final user = ref.read(currentUserProvider);
  if (user == null) return;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dlgCtx) => AlertDialog(
      backgroundColor: AppColors.paperWhite,
      title: Text(
        l10n.backupDownloadTitle,
        style: AppTheme.ledgerText(fontSize: 20, color: AppColors.maroon),
      ),
      content: Text(
        l10n.backupDownloadWarning,
        key: const ValueKey('backup_download_warning_text'),
        style: AppTheme.uiText(
          fontSize: 14.5,
          fontWeight: FontWeight.w400,
          color: AppColors.ink,
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('backup_download_cancel_btn'),
          onPressed: () => Navigator.of(dlgCtx).pop(false),
          child: Text(l10n.bakiCancelButton),
        ),
        ElevatedButton(
          key: const ValueKey('backup_download_confirm_btn'),
          onPressed: () => Navigator.of(dlgCtx).pop(true),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.maroon,
            foregroundColor: AppColors.goldLight,
            elevation: 0,
          ),
          child: Text(l10n.backupDownloadConfirmButton),
        ),
      ],
    ),
  );

  if (confirmed != true) return;

  final service = ref.read(backupRestoreServiceProvider);
  final exporter = ref.read(backupExporterProvider);
  final today = ref.read(todayDateKeyProvider);

  try {
    final jsonContent = await service.exportBackupJson(user.uid);
    await exporter.exportJson(
      fileName: 'lal_khata_backup_$today.json',
      jsonContent: jsonContent,
    );
    showAppSnackBar(l10n.backupDownloadSuccess);
  } catch (_) {
    showAppSnackBar(l10n.genericError);
  }
}

/// Picks a JSON backup file, validates the ENTIRE file before writing anything,
/// displays a preview + confirmation sheet, and restores only missing records
/// through the encrypted v2 repositories.
Future<void> showRestoreBackupFlow(
  BuildContext context,
  WidgetRef ref,
) async {
  final l10n = AppLocalizations.of(context);
  final user = ref.read(currentUserProvider);
  if (user == null) return;

  final picker = ref.read(backupFilePickerProvider);
  final service = ref.read(backupRestoreServiceProvider);

  final String? rawJson;
  try {
    rawJson = await picker.pickJsonFile();
  } on BackupValidationException catch (e) {
    showAppSnackBar(localizeBackupValidationError(l10n, e.code));
    return;
  } catch (_) {
    showAppSnackBar(l10n.restoreErrInvalidFile);
    return;
  }

  if (rawJson == null) return; // User cancelled file picker

  final ParsedBackup parsed;
  try {
    parsed = BackupValidator.parseAndValidate(rawJson);
  } on BackupValidationException catch (e) {
    showAppSnackBar(localizeBackupValidationError(l10n, e.code));
    return;
  }

  final RestorePlan plan;
  try {
    plan = await service.planRestore(uid: user.uid, backup: parsed);
  } catch (_) {
    showAppSnackBar(l10n.genericError);
    return;
  }

  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.paper,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetCtx) => _RestorePreviewSheet(uid: user.uid, plan: plan),
  );
}

class _RestorePreviewSheet extends ConsumerStatefulWidget {
  const _RestorePreviewSheet({required this.uid, required this.plan});

  final String uid;
  final RestorePlan plan;

  @override
  ConsumerState<_RestorePreviewSheet> createState() =>
      _RestorePreviewSheetState();
}

class _RestorePreviewSheetState extends ConsumerState<_RestorePreviewSheet> {
  bool _restoring = false;
  int _done = 0;
  int _total = 0;
  String? _error;

  Future<void> _confirmRestore() async {
    if (_restoring) return;
    final l10n = AppLocalizations.of(context);
    final isBn = Localizations.localeOf(context).languageCode == 'bn';
    final service = ref.read(backupRestoreServiceProvider);
    final sessionEpoch = ref.read(sessionEpochProvider.notifier);

    setState(() {
      _restoring = true;
      _error = null;
      _done = 0;
      _total = widget.plan.totalToAdd;
    });

    try {
      final result = await service.executeRestore(
        uid: widget.uid,
        plan: widget.plan,
        onProgress: (done, total) {
          if (mounted) {
            setState(() {
              _done = done;
              _total = total;
            });
          }
        },
      );
      sessionEpoch.bump();
      if (mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
      final countStr = BanglaFormatters.formatInt(
        result.totalAdded,
        bangla: isBn,
      );
      showAppSnackBar(l10n.restoreSuccessMessage(countStr));
    } on RestoreBlockedByOpeningDateException catch (e) {
      if (!mounted) return;
      final formattedDate = BanglaFormatters.formatDayMonthYear(
        e.currentOpeningDate,
        bangla: isBn,
      );
      setState(() {
        _restoring = false;
        _error = l10n.restoreBlockedOpeningDateError(formattedDate);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _restoring = false;
        _error = l10n.genericError;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isBn = Localizations.localeOf(context).languageCode == 'bn';
    final plan = widget.plan;
    final b = plan.backup;
    String fmtInt(int n) => BanglaFormatters.formatInt(n, bangla: isBn);

    final canRestore =
        !plan.blockedByOpeningDate &&
        (plan.totalToAdd > 0 || plan.willImportOpeningBalances);

    final formattedOpeningDate = plan.currentOpeningDate.isNotEmpty
        ? BanglaFormatters.formatDayMonthYear(
            plan.currentOpeningDate,
            bangla: isBn,
          )
        : '';

    final maxHeight = MediaQuery.of(context).size.height * 0.85;

    return SafeArea(
      key: const ValueKey('restore_preview_sheet'),
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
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
                l10n.restorePreviewTitle,
                style: AppTheme.ledgerText(
                  fontSize: 21,
                  color: AppColors.maroon,
                ),
              ),
              const SizedBox(height: 12),

              // Summary card: counts & date range
              Material(
                color: AppColors.paperWhite,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: const BorderSide(color: AppColors.border),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.restorePreviewRecordsSummary(
                          fmtInt(b.entries.length),
                          fmtInt(b.people.length),
                          fmtInt(b.totalTxnCount),
                          fmtInt(b.reconciliations.length),
                          fmtInt(b.listItems.length),
                        ),
                        key: const ValueKey('restore_preview_counts'),
                        style: AppTheme.uiText(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          color: AppColors.ink,
                        ),
                      ),
                      if (b.earliestDate != null && b.latestDate != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          l10n.restorePreviewDateRange(
                            BanglaFormatters.formatDayMonthYear(
                              b.earliestDate!,
                              bangla: isBn,
                            ),
                            BanglaFormatters.formatDayMonthYear(
                              b.latestDate!,
                              bangla: isBn,
                            ),
                          ),
                          key: const ValueKey('restore_preview_date_range'),
                          style: AppTheme.uiText(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                      const Divider(height: 18, color: AppColors.ruleTan),
                      Text(
                        l10n.restorePreviewToAdd(fmtInt(plan.totalToAdd)),
                        key: const ValueKey('restore_preview_to_add'),
                        style: AppTheme.uiText(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.joma,
                        ),
                      ),
                      if (plan.totalSkipped > 0) ...[
                        const SizedBox(height: 4),
                        Text(
                          l10n.restorePreviewSkipped(fmtInt(plan.totalSkipped)),
                          key: const ValueKey('restore_preview_skipped'),
                          style: AppTheme.uiText(
                            fontSize: 13,
                            fontWeight: FontWeight.w400,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Text(
                        plan.willImportOpeningBalances
                            ? l10n.restorePreviewOpeningImport
                            : l10n.restorePreviewOpeningKeep,
                        style: AppTheme.uiText(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w400,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Deleted records return notice (always shown)
              Material(
                color: AppColors.paperCard,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: const BorderSide(color: AppColors.border),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    l10n.restorePreviewDeletedReturnNotice,
                    key: const ValueKey('restore_deleted_return_notice'),
                    style: AppTheme.uiText(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: AppColors.ink,
                    ),
                  ),
                ),
              ),

              if (plan.differentAccountWarning) ...[
                const SizedBox(height: 12),
                Material(
                  key: const ValueKey('restore_diff_account_warning'),
                  color: AppColors.paperWhite,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: const BorderSide(
                      color: AppColors.marginRed,
                      width: 1.5,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      l10n.restoreDifferentAccountWarning,
                      style: AppTheme.uiText(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.khoroch,
                      ),
                    ),
                  ),
                ),
              ],

              if (plan.blockedByOpeningDate) ...[
                const SizedBox(height: 12),
                Material(
                  key: const ValueKey('restore_blocked_opening_date_error'),
                  color: AppColors.paperWhite,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: const BorderSide(
                      color: AppColors.khoroch,
                      width: 1.5,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      l10n.restoreBlockedOpeningDateError(formattedOpeningDate),
                      style: AppTheme.uiText(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.khoroch,
                      ),
                    ),
                  ),
                ),
              ] else if (!canRestore) ...[
                const SizedBox(height: 12),
                Text(
                  l10n.restoreNothingToAdd,
                  key: const ValueKey('restore_nothing_to_add_text'),
                  style: AppTheme.uiText(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.muted,
                  ),
                ),
              ],

              if (_restoring) ...[
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: _total > 0 ? (_done / _total).clamp(0.0, 1.0) : null,
                    minHeight: 7,
                    backgroundColor: AppColors.paperDark,
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      AppColors.joma,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  l10n.restoreProgressLabel(fmtInt(_done), fmtInt(_total)),
                  textAlign: TextAlign.center,
                  style: AppTheme.uiText(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
              ],

              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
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
                      key: const ValueKey('restore_cancel_btn'),
                      onPressed: _restoring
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
                    child: ElevatedButton(
                      key: const ValueKey('restore_confirm_btn'),
                      onPressed: (canRestore && !_restoring)
                          ? _confirmRestore
                          : null,
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        backgroundColor: AppColors.maroon,
                        foregroundColor: AppColors.goldLight,
                        disabledBackgroundColor: AppColors.border,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: Text(
                        l10n.restoreConfirmButton,
                        style: AppTheme.uiText(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: (canRestore && !_restoring)
                              ? AppColors.goldLight
                              : AppColors.muted,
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

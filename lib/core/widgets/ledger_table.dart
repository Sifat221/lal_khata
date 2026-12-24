import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

class LedgerColumnSpec {
  const LedgerColumnSpec({
    required this.label,
    this.width,
    this.flex = 1,
    this.alignment = Alignment.centerLeft,
    this.headerColor = AppColors.muted,
  });

  final String label;
  final double? width;
  final int flex;
  final Alignment alignment;
  final Color headerColor;
}

class LedgerTableRowData {
  const LedgerTableRowData({
    required this.cells,
    this.isTotal = false,
    this.isEmphasized = false,
  });

  final List<Widget> cells;
  final bool isTotal;
  final bool isEmphasized;
}

/// Reusable custom ruled paper table (no `DataTable`) with red vertical rules,
/// tan horizontal lines, and a double horizontal red divider above total rows.
class LedgerTable extends StatelessWidget {
  const LedgerTable({
    super.key,
    required this.columns,
    required this.rows,
    this.totalRow,
    this.minRowHeight = 44,
  });

  final List<LedgerColumnSpec> columns;
  final List<LedgerTableRowData> rows;
  final LedgerTableRowData? totalRow;
  final double minRowHeight;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.paperWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border, width: 1),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildRow(
              backgroundColor: AppColors.paperWhite,
              showBottomTanRule: false,
              minHeight: 38,
              cells: [
                for (final col in columns)
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: col.alignment,
                    child: Text(
                      col.label,
                      maxLines: 1,
                      style: AppTheme.uiText(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: col.headerColor,
                      ),
                    ),
                  ),
              ],
            ),
            Container(height: 1.5, color: AppColors.marginRed),
            for (var i = 0; i < rows.length; i++)
              _buildRow(
                backgroundColor: rows[i].isEmphasized
                    ? AppColors.paperDark
                    : AppColors.paperWhite,
                showBottomTanRule: i < rows.length - 1,
                minHeight: minRowHeight,
                cells: rows[i].cells,
              ),
            if (totalRow != null) ...[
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
                    child: ColoredBox(color: AppColors.paperWhite),
                  ),
                  SizedBox(
                    height: 1,
                    width: double.infinity,
                    child: ColoredBox(color: AppColors.marginRed),
                  ),
                ],
              ),
              _buildRow(
                backgroundColor: AppColors.paperDark,
                showBottomTanRule: false,
                minHeight: minRowHeight,
                cells: totalRow!.cells,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildRow({
    required Color backgroundColor,
    required bool showBottomTanRule,
    required double minHeight,
    required List<Widget> cells,
  }) {
    return Container(
      constraints: BoxConstraints(minHeight: minHeight),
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
            for (var i = 0; i < columns.length; i++) ...[
              if (i > 0)
                const SizedBox(
                  width: 1,
                  child: ColoredBox(color: AppColors.marginRed),
                ),
              if (columns[i].width != null)
                SizedBox(
                  width: columns[i].width,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    child: Align(
                      alignment: columns[i].alignment,
                      child: cells[i],
                    ),
                  ),
                )
              else
                Expanded(
                  flex: columns[i].flex,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    child: Align(
                      alignment: columns[i].alignment,
                      child: cells[i],
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

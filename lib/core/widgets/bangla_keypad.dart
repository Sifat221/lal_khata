import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../utils/bangla_formatters.dart';

/// Shared 4x3 custom Bangla numeric keypad (digits `১`–`৯`, `.`, `০`, backspace)
/// used on both Write Entry (`/write`) and the Baki settle sheet.
class BanglaKeypad extends StatelessWidget {
  const BanglaKeypad({
    super.key,
    required this.isBangla,
    required this.backspaceTooltip,
    required this.onDigit,
    required this.onDecimal,
    required this.onBackspace,
    this.onClear,
    this.keyPrefix = 'keypad',
    this.buttonHeight = 50,
  });

  final bool isBangla;
  final String backspaceTooltip;
  final ValueChanged<String> onDigit;
  final VoidCallback onDecimal;
  final VoidCallback onBackspace;
  final VoidCallback? onClear;
  final String keyPrefix;
  final double buttonHeight;

  static const _rows = [
    ['1', '2', '3'],
    ['4', '5', '6'],
    ['7', '8', '9'],
  ];

  /// Pure helper that applies a keypad digit press to a raw ASCII amount string.
  static String appendDigit(String current, String digit) {
    if (current.contains('.')) {
      final dotIdx = current.indexOf('.');
      final fracLen = current.length - dotIdx - 1;
      if (fracLen >= 2) return current;
      return '$current$digit';
    }
    if (current.length >= 8) return current;
    if (current == '0') return digit;
    return '$current$digit';
  }

  /// Pure helper that applies a decimal point press to a raw ASCII amount string.
  static String appendDecimal(String current) {
    if (current.contains('.')) return current;
    if (current.isEmpty) return '0.';
    return '$current.';
  }

  /// Pure helper that deletes the last character from a raw ASCII amount string.
  static String backspace(String current) {
    if (current.isEmpty) return current;
    return current.substring(0, current.length - 1);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var r = 0; r < _rows.length; r++) ...[
          if (r > 0) const SizedBox(height: 8),
          Row(
            children: [
              for (var c = 0; c < 3; c++) ...[
                if (c > 0) const SizedBox(width: 8),
                Expanded(
                  child: _KeypadButton(
                    key: ValueKey('${keyPrefix}_${_rows[r][c]}'),
                    height: buttonHeight,
                    onTap: () => onDigit(_rows[r][c]),
                    child: Text(
                      isBangla
                          ? BanglaFormatters.toBanglaDigits(_rows[r][c])
                          : _rows[r][c],
                      style: AppTheme.ledgerText(
                        fontSize: 22,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _KeypadButton(
                key: ValueKey('${keyPrefix}_dot'),
                height: buttonHeight,
                onTap: onDecimal,
                child: Text(
                  '.',
                  style: AppTheme.ledgerText(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _KeypadButton(
                key: ValueKey('${keyPrefix}_0'),
                height: buttonHeight,
                onTap: () => onDigit('0'),
                child: Text(
                  isBangla ? BanglaFormatters.toBanglaDigits('0') : '0',
                  style: AppTheme.ledgerText(
                    fontSize: 22,
                    color: AppColors.ink,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Semantics(
                button: true,
                label: backspaceTooltip,
                child: _KeypadButton(
                  key: ValueKey('${keyPrefix}_backspace'),
                  height: buttonHeight,
                  onTap: onBackspace,
                  onLongPress: onClear,
                  child: const Icon(
                    Icons.backspace_outlined,
                    size: 22,
                    color: AppColors.ink,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _KeypadButton extends StatelessWidget {
  const _KeypadButton({
    super.key,
    required this.height,
    required this.onTap,
    required this.child,
    this.onLongPress,
  });

  final double height;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.paperCard,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          constraints: BoxConstraints(minHeight: height < 44 ? 44 : height),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.border, width: 1),
          ),
          child: child,
        ),
      ),
    );
  }
}

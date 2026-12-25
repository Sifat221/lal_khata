import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../utils/bangla_formatters.dart';

/// Parsed physical keyboard action handled by [BanglaKeypad].
enum BanglaKeypadKeyKind { digit, decimal, backspace, enter }

class BanglaKeypadKeyAction {
  const BanglaKeypadKeyAction(this.kind, [this.digit]);

  final BanglaKeypadKeyKind kind;
  final String? digit;
}

/// Shared 4x3 custom Bangla numeric keypad (digits `১`–`৯`, `.`, `০`, backspace)
/// used on Write Entry (`/write`), Baki settle sheet, and opening/estimate sheets.
///
/// On web (or whenever [enablePhysicalKeyboard] is true), also accepts physical
/// keyboard input (digits, `.`, Backspace, Enter) when no [EditableText] has
/// primary focus and the hosting route is top-most.
class BanglaKeypad extends StatefulWidget {
  const BanglaKeypad({
    super.key,
    required this.isBangla,
    required this.backspaceTooltip,
    required this.onDigit,
    required this.onDecimal,
    required this.onBackspace,
    this.onClear,
    this.onEnter,
    this.enablePhysicalKeyboard = kIsWeb,
    this.keyPrefix = 'keypad',
    this.buttonHeight = 50,
  });

  final bool isBangla;
  final String backspaceTooltip;
  final ValueChanged<String> onDigit;
  final VoidCallback onDecimal;
  final VoidCallback onBackspace;
  final VoidCallback? onClear;
  final VoidCallback? onEnter;
  final bool enablePhysicalKeyboard;
  final String keyPrefix;
  final double buttonHeight;

  static const _rows = [
    ['1', '2', '3'],
    ['4', '5', '6'],
    ['7', '8', '9'],
  ];

  static const Map<String, String> _banglaToAsciiDigit = {
    '০': '0',
    '১': '1',
    '২': '2',
    '৩': '3',
    '৪': '4',
    '৫': '5',
    '৬': '6',
    '৭': '7',
    '৮': '8',
    '৯': '9',
  };

  /// Maps a hardware [KeyEvent] to a [BanglaKeypadKeyAction], or `null` if
  /// the key is not a keypad control (or is a key-up event).
  static BanglaKeypadKeyAction? classifyKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return null;

    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.backspace) {
      return const BanglaKeypadKeyAction(BanglaKeypadKeyKind.backspace);
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      return const BanglaKeypadKeyAction(BanglaKeypadKeyKind.enter);
    }
    if (key == LogicalKeyboardKey.period ||
        key == LogicalKeyboardKey.numpadDecimal) {
      return const BanglaKeypadKeyAction(BanglaKeypadKeyKind.decimal);
    }

    final mappedNumpad = switch (key) {
      LogicalKeyboardKey.digit0 || LogicalKeyboardKey.numpad0 => '0',
      LogicalKeyboardKey.digit1 || LogicalKeyboardKey.numpad1 => '1',
      LogicalKeyboardKey.digit2 || LogicalKeyboardKey.numpad2 => '2',
      LogicalKeyboardKey.digit3 || LogicalKeyboardKey.numpad3 => '3',
      LogicalKeyboardKey.digit4 || LogicalKeyboardKey.numpad4 => '4',
      LogicalKeyboardKey.digit5 || LogicalKeyboardKey.numpad5 => '5',
      LogicalKeyboardKey.digit6 || LogicalKeyboardKey.numpad6 => '6',
      LogicalKeyboardKey.digit7 || LogicalKeyboardKey.numpad7 => '7',
      LogicalKeyboardKey.digit8 || LogicalKeyboardKey.numpad8 => '8',
      LogicalKeyboardKey.digit9 || LogicalKeyboardKey.numpad9 => '9',
      _ => null,
    };
    if (mappedNumpad != null) {
      return BanglaKeypadKeyAction(BanglaKeypadKeyKind.digit, mappedNumpad);
    }

    final ch = event.character;
    if (ch != null && ch.length == 1) {
      if (ch == '.') {
        return const BanglaKeypadKeyAction(BanglaKeypadKeyKind.decimal);
      }
      if (ch.codeUnitAt(0) >= 0x30 && ch.codeUnitAt(0) <= 0x39) {
        return BanglaKeypadKeyAction(BanglaKeypadKeyKind.digit, ch);
      }
      final banglaDigit = _banglaToAsciiDigit[ch];
      if (banglaDigit != null) {
        return BanglaKeypadKeyAction(BanglaKeypadKeyKind.digit, banglaDigit);
      }
    }

    return null;
  }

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
  State<BanglaKeypad> createState() => _BanglaKeypadState();
}

class _BanglaKeypadState extends State<BanglaKeypad> {
  bool _listening = false;

  @override
  void initState() {
    super.initState();
    _syncKeyboardListener();
  }

  @override
  void didUpdateWidget(covariant BanglaKeypad oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enablePhysicalKeyboard != widget.enablePhysicalKeyboard) {
      _syncKeyboardListener();
    }
  }

  @override
  void dispose() {
    if (_listening) {
      HardwareKeyboard.instance.removeHandler(_handleHardwareKey);
      _listening = false;
    }
    super.dispose();
  }

  void _syncKeyboardListener() {
    if (widget.enablePhysicalKeyboard && !_listening) {
      HardwareKeyboard.instance.addHandler(_handleHardwareKey);
      _listening = true;
    } else if (!widget.enablePhysicalKeyboard && _listening) {
      HardwareKeyboard.instance.removeHandler(_handleHardwareKey);
      _listening = false;
    }
  }

  bool _isTextFieldFocused() {
    final focusCtx = FocusManager.instance.primaryFocus?.context;
    if (focusCtx == null) return false;
    if (focusCtx.widget is EditableText) return true;
    return focusCtx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  bool _handleHardwareKey(KeyEvent event) {
    if (!mounted || !widget.enablePhysicalKeyboard) return false;
    // Never hijack typing inside a TextField (e.g., বিবরণ).
    if (_isTextFieldFocused()) return false;
    // Only respond when this keypad's route is currently active on top.
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return false;

    final action = BanglaKeypad.classifyKeyEvent(event);
    if (action == null) return false;

    switch (action.kind) {
      case BanglaKeypadKeyKind.digit:
        widget.onDigit(action.digit!);
        return true;
      case BanglaKeypadKeyKind.decimal:
        widget.onDecimal();
        return true;
      case BanglaKeypadKeyKind.backspace:
        widget.onBackspace();
        return true;
      case BanglaKeypadKeyKind.enter:
        if (widget.onEnter != null) {
          widget.onEnter!();
          return true;
        }
        return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var r = 0; r < BanglaKeypad._rows.length; r++) ...[
          if (r > 0) const SizedBox(height: 8),
          Row(
            children: [
              for (var c = 0; c < 3; c++) ...[
                if (c > 0) const SizedBox(width: 8),
                Expanded(
                  child: _KeypadButton(
                    key: ValueKey(
                      '${widget.keyPrefix}_${BanglaKeypad._rows[r][c]}',
                    ),
                    height: widget.buttonHeight,
                    onTap: () => widget.onDigit(BanglaKeypad._rows[r][c]),
                    child: Text(
                      widget.isBangla
                          ? BanglaFormatters.toBanglaDigits(
                              BanglaKeypad._rows[r][c],
                            )
                          : BanglaKeypad._rows[r][c],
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
                key: ValueKey('${widget.keyPrefix}_dot'),
                height: widget.buttonHeight,
                onTap: widget.onDecimal,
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
                key: ValueKey('${widget.keyPrefix}_0'),
                height: widget.buttonHeight,
                onTap: () => widget.onDigit('0'),
                child: Text(
                  widget.isBangla ? BanglaFormatters.toBanglaDigits('0') : '0',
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
                label: widget.backspaceTooltip,
                child: _KeypadButton(
                  key: ValueKey('${widget.keyPrefix}_backspace'),
                  height: widget.buttonHeight,
                  onTap: widget.onBackspace,
                  onLongPress: widget.onClear,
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

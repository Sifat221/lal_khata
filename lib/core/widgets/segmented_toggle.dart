import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

class SegmentedOption<T> {
  const SegmentedOption({
    required this.value,
    required this.label,
    this.activeColor = AppColors.ink,
    this.key,
  });

  final T value;
  final String label;
  final Color activeColor;
  final Key? key;
}

/// Reusable paper-and-ink segmented control with >= 44px tap targets.
class SegmentedToggle<T> extends StatelessWidget {
  const SegmentedToggle({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.borderRadius = 10,
    this.fontSize = 14,
  });

  final List<SegmentedOption<T>> options;
  final T selected;
  final ValueChanged<T> onChanged;
  final double borderRadius;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 50),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.paperDark,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: AppColors.border, width: 1),
      ),
      child: Row(
        children: [
          for (final opt in options)
            Expanded(
              child: Material(
                color: selected == opt.value
                    ? opt.activeColor
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(borderRadius - 2),
                child: InkWell(
                  key: opt.key,
                  onTap: () => onChanged(opt.value),
                  borderRadius: BorderRadius.circular(borderRadius - 2),
                  child: Container(
                    alignment: Alignment.center,
                    constraints: const BoxConstraints(minHeight: 44),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 6,
                    ),
                    child: Text(
                      opt.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.uiText(
                        fontSize: fontSize,
                        fontWeight: selected == opt.value
                            ? FontWeight.w700
                            : FontWeight.w600,
                        color: selected == opt.value
                            ? AppColors.paperWhite
                            : AppColors.ink,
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

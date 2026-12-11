import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import 'scope_post.dart';

/// A row of text colours to pick from. The first, "Auto", keeps the card's own
/// text colour; tapping the chosen colour again goes back to Auto.
class InkPicker extends StatelessWidget {
  const InkPicker({super.key, required this.value, required this.onChanged});

  /// An index into [kInkChoices].
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    // The colour names grow with the text size, so the row has to as well.
    final label = MediaQuery.textScalerOf(context).scale(11) * 1.45;
    return SizedBox(
      height: 46 + label,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: kInkChoices.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (_, i) {
          final choice = kInkChoices[i];
          final on = i == value;
          final c = choice.color;
          return GestureDetector(
            onTap: () => onChanged(on && i != 0 ? 0 : i),
            child: Column(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: c ?? Colors.white,
                    border: Border.all(
                      color: on ? AppColors.textPrimary : AppColors.border,
                      width: on ? 2.5 : 1,
                    ),
                  ),
                  child: c == null
                      ? const Text(
                          'Aa',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textSecondary,
                          ),
                        )
                      : on
                      ? Icon(
                          Icons.check_rounded,
                          size: 18,
                          color: c.computeLuminance() > 0.6
                              ? Colors.black
                              : Colors.white,
                        )
                      : null,
                ),
                const SizedBox(height: 4),
                Text(
                  choice.name,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: on ? FontWeight.w800 : FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// 字母索引条：点击字母跳转到对应分组。
class AlphabetIndexBar extends StatelessWidget {
  const AlphabetIndexBar({super.key, required this.letters, required this.onSelected});

  final List<String> letters;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    if (letters.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 5),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(14),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final letter in letters)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onSelected(letter),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2.5, horizontal: 3),
                  child: Text(
                    letter,
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

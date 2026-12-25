import 'package:flutter/material.dart';

import '../../../theme/mvp3_tokens.dart';

class PlanningSteps extends StatelessWidget {
  const PlanningSteps({super.key, required this.step});
  final int step;
  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    const labels = ['Mong muốn', 'Kiểm tra', 'So sánh lịch'];
    return Semantics(
      label: 'Bước $step trên 3',
      child: Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (i, label) in labels.indexed)
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: i == 2 ? 0 : 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        height: 5,
                        decoration: BoxDecoration(
                          color: i < step ? t.accent : t.line,
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        label,
                        style: TextStyle(
                          color: i == step - 1 ? t.accent : t.muted,
                          fontWeight: i == step - 1
                              ? FontWeight.w700
                              : FontWeight.w500,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

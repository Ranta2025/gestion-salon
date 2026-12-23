import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';

/// Monthly goal progress bar (goal = month income target).
class GoalProgress extends StatelessWidget {
  final double current;
  final double? goal;
  final VoidCallback? onSetGoal;

  const GoalProgress({
    super.key,
    required this.current,
    required this.goal,
    this.onSetGoal,
  });

  @override
  Widget build(BuildContext context) {
    if (goal == null || goal! <= 0) {
      return InkWell(
        onTap: onSetGoal,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Icon(Icons.flag_outlined, color: context.colors.accentDeep),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Definí una meta mensual de ingresos para ver tu progreso',
                  style: TextStyle(color: context.colors.textSecondary),
                ),
              ),
              Icon(Icons.chevron_right, color: context.colors.textSecondary),
            ],
          ),
        ),
      );
    }

    final progress = (current / goal!).clamp(0.0, 1.0);
    final reached = current >= goal!;

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                reached ? '¡Meta alcanzada!' : 'Meta del mes',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            Text(
              Formatters.percent(current / goal! * 100),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 10,
            backgroundColor: context.colors.field,
            valueColor: AlwaysStoppedAnimation(context.colors.goal),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          reached
              ? '${Formatters.money(current)} de ${Formatters.money(goal!)}'
              : '${Formatters.money(current)} de ${Formatters.money(goal!)} · '
                  'faltan ${Formatters.money(goal! - current)}',
          style: TextStyle(
            fontSize: 12,
            color: context.colors.textSecondary,
          ),
        ),
      ],
    );
    return InkWell(
      onTap: onSetGoal,
      borderRadius: BorderRadius.circular(12),
      child: content,
    );
  }
}

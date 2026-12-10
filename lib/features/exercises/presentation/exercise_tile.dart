import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../domain/exercise_models.dart';

/// Fila de un ejercicio en las listas del catálogo.
class ExerciseTile extends StatelessWidget {
  const ExerciseTile(this.exercise, {super.key});

  final ExerciseSummary exercise;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final e = exercise;
    final muscles = e.primaryMuscles.map((m) => m.name).join(', ');
    return ListTile(
      onTap: () => context.push('${Routes.exercises}/${e.id}'),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: Container(
        width: 52,
        height: 52,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(12),
        ),
        // Miniatura de la animación si existe; si no, el ícono de la categoría.
        child: e.thumbnailUrl != null
            ? Image.network(
                e.thumbnailUrl!,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) =>
                    const Icon(Icons.play_circle_outline, color: AppColors.red),
              )
            : Icon(e.group?.icon ?? Icons.fitness_center, color: AppColors.red),
      ),
      title: Text(
        e.name,
        style: TextStyle(color: e.active ? null : AppColors.grey),
      ),
      subtitle: Text(
        [
          if (muscles.isNotEmpty) muscles,
          e.difficulty.label,
          if (!e.active) 'Inactivo',
        ].join(' · '),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: e.byTime
          ? const Tooltip(
              message: 'Por tiempo',
              child: Icon(Icons.timer_outlined, color: AppColors.grey),
            )
          : const Icon(Icons.chevron_right),
    );
  }
}

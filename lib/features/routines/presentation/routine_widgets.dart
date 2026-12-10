import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../exercises/domain/exercise_models.dart';

/// Miniatura de la animación del ejercicio, o el ícono de su grupo si no tiene.
class ExerciseThumb extends StatelessWidget {
  const ExerciseThumb({super.key, this.url, this.group, this.size = 56});

  final String? url;
  final MuscleGroup? group;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: size,
      height: size,
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Icon(
        group?.icon ?? Icons.fitness_center,
        color: AppColors.red,
        size: size * 0.45,
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: url == null
          ? fallback
          : Image.network(
              url!,
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => fallback,
            ),
    );
  }
}

/// Avisos del motor (lesión, alto impacto) en naranja.
class WarningLines extends StatelessWidget {
  const WarningLines(this.warnings, {super.key});
  final List<String> warnings;

  @override
  Widget build(BuildContext context) {
    if (warnings.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final w in warnings)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  size: 16,
                  color: AppColors.warning,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    w,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: AppColors.warning),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Etiqueta pequeña (por ejemplo "Ajustado").
class TagChip extends StatelessWidget {
  const TagChip(this.label, {super.key, this.color = AppColors.grey});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: color.withValues(alpha: 0.7)),
    ),
    child: Text(
      label,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color),
    ),
  );
}

/// Barra de tiempo: estimado contra disponible.
class TimeBudgetBar extends StatelessWidget {
  const TimeBudgetBar({
    super.key,
    required this.estimatedMin,
    required this.availableMin,
  });

  final int estimatedMin;
  final int availableMin;

  @override
  Widget build(BuildContext context) {
    final over = estimatedMin > availableMin;
    final color = over ? AppColors.warning : AppColors.success;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.timer_outlined, size: 18, color: color),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                '≈ $estimatedMin min de $availableMin disponibles',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            minHeight: 6,
            value: availableMin == 0
                ? 1
                : (estimatedMin / availableMin).clamp(0, 1).toDouble(),
            color: color,
            backgroundColor: Theme.of(
              context,
            ).colorScheme.surfaceContainerHighest,
          ),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/line_chart.dart';
import '../../measurements/domain/measurement_models.dart' show formatNumber;
import '../data/workouts_repository.dart';
import '../domain/workout_models.dart';
import 'progress_page.dart' show ProgressErrorView, shortDate;

/// Pestaña "Fuerza" de Mi progreso: 1RM estimado por ejercicio.
class StrengthView extends ConsumerStatefulWidget {
  const StrengthView({super.key});

  /// Semanas que se muestran.
  static const weeks = 12;

  @override
  ConsumerState<StrengthView> createState() => _StrengthViewState();
}

class _StrengthViewState extends ConsumerState<StrengthView>
    with AutomaticKeepAliveClientMixin {
  StrengthReport? _report;
  ApiException? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final r = await ref
          .read(workoutsRepositoryProvider)
          .strength(weeks: StrengthView.weeks);
      if (mounted) setState(() => _report = r);
    } catch (e) {
      if (mounted) setState(() => _error = ApiException.from(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final report = _report;
    if (report == null) {
      return Center(
        child: _error == null
            ? const CircularProgressIndicator()
            : ProgressErrorView(_error!, onRetry: _load),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.fitness_center, color: AppColors.red),
              title: const Text('Fuerza estimada (1RM)'),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'El peso que podrías levantar una vez, calculado con tus '
                  'series de hasta ${report.maxReps} repeticiones de las '
                  'últimas ${StrengthView.weeks} semanas. Sirve para ver si '
                  'progresas; no es una prueba de máximo.',
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (report.exercises.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    const Icon(
                      Icons.show_chart,
                      size: 44,
                      color: AppColors.grey,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Aún no hay datos de fuerza',
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'En el modo entrenamiento, escribe el peso de tus series '
                      '(de 1 a ${report.maxReps} repeticiones) y aquí verás '
                      'cómo avanzas en cada ejercicio.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppColors.grey,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else ...[
            for (final e in report.exercises) _ExerciseCard(e),
            const SizedBox(height: 8),
            Text(
              'Para comparar bien, usa siempre la misma técnica y el mismo '
              'rango de movimiento.',
              style: theme.textTheme.bodySmall?.copyWith(color: AppColors.grey),
            ),
          ],
        ],
      ),
    );
  }
}

class _ExerciseCard extends StatelessWidget {
  const _ExerciseCard(this.e);
  final ExerciseStrength e;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final last = e.points.last;
    final pct = e.changePct;
    final (label, color) = switch (pct) {
      null => ('Pocos datos', AppColors.grey),
      final p when p >= ExerciseStrength.stablePct => (
        '+${formatNumber(p)} %',
        AppColors.success,
      ),
      final p when p <= -ExerciseStrength.stablePct => (
        '−${formatNumber(p.abs())} %',
        AppColors.warning,
      ),
      _ => ('Estable', AppColors.grey),
    };
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 52,
                    height: 52,
                    child: e.thumbnailUrl == null
                        ? const ColoredBox(
                            color: AppColors.charcoal,
                            child: Icon(
                              Icons.fitness_center,
                              color: AppColors.grey,
                            ),
                          )
                        : Image.network(
                            e.thumbnailUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const ColoredBox(
                              color: AppColors.charcoal,
                              child: Icon(
                                Icons.fitness_center,
                                color: AppColors.grey,
                              ),
                            ),
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(e.name, style: theme.textTheme.titleMedium),
                      Text(
                        '≈ ${formatNumber(last.e1rmKg)} kg · mejor serie '
                        '${last.reps} × ${formatNumber(last.weightKg)} kg',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    label,
                    style: theme.textTheme.labelMedium?.copyWith(color: color),
                  ),
                ),
              ],
            ),
            if (e.points.length > 1) ...[
              const SizedBox(height: 10),
              SimpleLineChart(
                points: [for (final p in e.points) (p.week, p.e1rmKg)],
                height: 44,
                compact: true,
              ),
              const SizedBox(height: 4),
              Text(
                'Desde la semana del ${shortDate(e.points.first.week)} · '
                '${e.sessions} ${e.sessions == 1 ? 'sesión' : 'sesiones'}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.grey,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

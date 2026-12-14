import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../cycles/presentation/cycles_view.dart';
import '../../measurements/presentation/measurements_view.dart';
import '../data/workouts_repository.dart';
import '../domain/workout_models.dart';
import 'strength_view.dart';

const _months = [
  'ene',
  'feb',
  'mar',
  'abr',
  'may',
  'jun',
  'jul',
  'ago',
  'sep',
  'oct',
  'nov',
  'dic',
];
const _weekdays = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];

/// "Jue 10 dic · 18:05"
String sessionDate(DateTime d) =>
    '${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]} · '
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// "7 dic"
String shortDate(DateTime d) => '${d.day} ${_months[d.month - 1]}';

/// "1 h 05 min" o "48 min"
String minutesText(int m) => m >= 60
    ? '${m ~/ 60} h ${(m % 60).toString().padLeft(2, '0')} min'
    : '$m min';

/// Mi progreso: constancia por semana e historial, medidas corporales y
/// fuerza estimada por ejercicio.
class ProgressPage extends ConsumerStatefulWidget {
  const ProgressPage({super.key, this.initialTab = 0});

  /// 0: constancia, 1: medidas, 2: fuerza, 3: ciclos.
  final int initialTab;

  static const pageSize = 20;

  @override
  ConsumerState<ProgressPage> createState() => _ProgressPageState();
}

class _ProgressPageState extends ConsumerState<ProgressPage> {
  WorkoutStats? _stats;
  final List<WorkoutLog> _history = [];
  bool _hasMore = false;
  bool _loadingMore = false;
  ApiException? _error;

  WorkoutsRepository get _repo => ref.read(workoutsRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final stats = _repo.stats();
      final history = _repo.history(limit: ProgressPage.pageSize);
      final (s, h) = (await stats, await history);
      if (!mounted) return;
      setState(() {
        _stats = s;
        _history
          ..clear()
          ..addAll(h);
        _hasMore = h.length == ProgressPage.pageSize;
      });
    } catch (e) {
      if (mounted) setState(() => _error = ApiException.from(e));
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _history.isEmpty) return;
    setState(() => _loadingMore = true);
    try {
      final more = await _repo.history(
        limit: ProgressPage.pageSize,
        before: _history.last.finishedAt,
      );
      if (!mounted) return;
      setState(() {
        _history.addAll(more);
        _hasMore = more.length == ProgressPage.pageSize;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(ApiException.from(e).message)));
      }
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final stats = _stats;
    Widget constrained(Widget child) => Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: child,
      ),
    );
    return DefaultTabController(
      length: 4,
      initialIndex: widget.initialTab,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Mi progreso'),
          bottom: const TabBar(
            // Cuatro pestañas fijas: caben en un celular con poco margen.
            labelPadding: EdgeInsets.symmetric(horizontal: 4),
            tabs: [
              Tab(text: 'Constancia'),
              Tab(text: 'Medidas'),
              Tab(text: 'Fuerza'),
              Tab(text: 'Ciclos'),
            ],
          ),
        ),
        body: SafeArea(
          child: TabBarView(
            children: [
              constrained(_constancy(stats)),
              constrained(const MeasurementsView()),
              constrained(const StrengthView()),
              constrained(const CyclesView()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _constancy(WorkoutStats? stats) {
    return stats == null
        ? Center(
            child: _error == null
                ? const CircularProgressIndicator()
                : ProgressErrorView(_error!, onRetry: _load),
          )
        : RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                _WeekCard(stats),
                const SizedBox(height: 12),
                _MonthRow(stats),
                const SizedBox(height: 12),
                _WeeksChart(stats),
                const SizedBox(height: 24),
                Text(
                  'HISTORIAL',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: AppColors.grey,
                    fontSize: 18,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 8),
                if (_history.isEmpty)
                  const _NoSessions()
                else ...[
                  for (final w in _history) _SessionTile(w),
                  if (_hasMore)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: OutlinedButton(
                        onPressed: _loadingMore ? null : _loadMore,
                        child: Text(_loadingMore ? 'Cargando…' : 'Ver más'),
                      ),
                    ),
                ],
              ],
            ),
          );
  }
}

class ProgressErrorView extends StatelessWidget {
  const ProgressErrorView(this.error, {super.key, required this.onRetry});
  final ApiException error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final expired = error.code == 'MEMBERSHIP_EXPIRED';
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            expired ? Icons.lock_clock_outlined : Icons.cloud_off_outlined,
            size: 44,
            color: expired ? AppColors.warning : AppColors.grey,
          ),
          const SizedBox(height: 12),
          Text(error.message, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          expired
              ? FilledButton(
                  onPressed: () => context.push(Routes.membership),
                  child: const Text('Ver mi membresía'),
                )
              : OutlinedButton(
                  onPressed: onRetry,
                  child: const Text('Reintentar'),
                ),
        ],
      ),
    );
  }
}

/// Esta semana frente a la meta de días del perfil.
class _WeekCard extends StatelessWidget {
  const _WeekCard(this.stats);
  final WorkoutStats stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final goal = stats.weekGoal;
    final done = stats.weekSessions;
    final reached = goal != null && done >= goal;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            SizedBox.square(
              dimension: 84,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox.square(
                    dimension: 84,
                    child: CircularProgressIndicator(
                      value: goal == null || goal == 0
                          ? (done > 0 ? 1 : 0)
                          : (done / goal).clamp(0, 1).toDouble(),
                      strokeWidth: 8,
                      color: reached ? AppColors.success : AppColors.red,
                      backgroundColor:
                          theme.colorScheme.surfaceContainerHighest,
                    ),
                  ),
                  Text(
                    goal == null ? '$done' : '$done/$goal',
                    key: const Key('progress.week'),
                    style: theme.textTheme.headlineSmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Esta semana', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 4),
                  Text(
                    goal == null
                        ? '$done ${done == 1 ? 'entrenamiento' : 'entrenamientos'}'
                        : reached
                        ? '¡Cumpliste tu meta de $goal días!'
                        : 'Te ${goal - done == 1 ? 'falta' : 'faltan'} '
                              '${goal - done} de $goal días',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: reached
                          ? AppColors.success
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MonthRow extends StatelessWidget {
  const _MonthRow(this.stats);
  final WorkoutStats stats;

  @override
  Widget build(BuildContext context) {
    Widget tile(String value, String label, Key key) => Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          child: Column(
            children: [
              FittedBox(
                child: Text(
                  value,
                  key: key,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: AppColors.grey),
              ),
            ],
          ),
        ),
      ),
    );
    return Row(
      children: [
        tile(
          '${stats.monthSessions}',
          'Entrenamientos\neste mes',
          const Key('progress.monthSessions'),
        ),
        const SizedBox(width: 8),
        tile(
          minutesText(stats.monthMinutes),
          'Tiempo\neste mes',
          const Key('progress.monthMinutes'),
        ),
        const SizedBox(width: 8),
        tile(
          '${stats.monthSets}',
          'Series\neste mes',
          const Key('progress.monthSets'),
        ),
      ],
    );
  }
}

/// Barras de entrenamientos por semana con la línea de la meta.
class _WeeksChart extends StatelessWidget {
  const _WeeksChart(this.stats);
  final WorkoutStats stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final weeks = stats.weeks;
    if (weeks.isEmpty) return const SizedBox.shrink();
    final goal = stats.weekGoal ?? 0;
    final top = [
      goal,
      ...weeks.map((w) => w.sessions),
      1,
    ].reduce((a, b) => a > b ? a : b);
    const height = 120.0;
    // Alto disponible para la barra: se reservan 16 px para el número encima.
    const barMax = height - 16;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Últimas ${weeks.length} semanas',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: height + 20,
              child: Stack(
                children: [
                  if (goal > 0)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 20 + barMax * goal / top,
                      child: Row(
                        children: [
                          Expanded(
                            child: Container(
                              height: 1,
                              color: AppColors.success.withValues(alpha: 0.6),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Meta',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AppColors.success,
                            ),
                          ),
                        ],
                      ),
                    ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final (i, w) in weeks.indexed)
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              SizedBox(
                                height: 16,
                                child: w.sessions > 0
                                    ? FittedBox(
                                        child: Text(
                                          '${w.sessions}',
                                          style: theme.textTheme.labelSmall,
                                        ),
                                      )
                                    : null,
                              ),
                              Container(
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                ),
                                height: w.sessions == 0
                                    ? 3
                                    : barMax * w.sessions / top,
                                decoration: BoxDecoration(
                                  color: i == weeks.length - 1
                                      ? AppColors.red
                                      : AppColors.red.withValues(alpha: 0.45),
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(4),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),
                              SizedBox(
                                height: 16,
                                child: FittedBox(
                                  child: Text(
                                    i == weeks.length - 1
                                        ? 'Hoy'
                                        : shortDate(w.start),
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: AppColors.grey,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'En total: ${stats.totalSessions} '
              '${stats.totalSessions == 1 ? 'entrenamiento' : 'entrenamientos'}'
              ' · ${minutesText(stats.totalMinutes)}',
              style: theme.textTheme.bodySmall?.copyWith(color: AppColors.grey),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoSessions extends StatelessWidget {
  const _NoSessions();

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const Icon(Icons.fitness_center, size: 40, color: AppColors.red),
          const SizedBox(height: 12),
          const Text(
            'Aún no has registrado entrenamientos',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => context.push(Routes.routines),
            child: const Text('Ir a mis rutinas'),
          ),
        ],
      ),
    ),
  );
}

class _SessionTile extends StatelessWidget {
  const _SessionTile(this.w);
  final WorkoutLog w;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final when = w.finishedAt ?? w.startedAt;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          onTap: () => showModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            showDragHandle: true,
            builder: (_) => SessionSheet(w),
          ),
          leading: CircleAvatar(
            backgroundColor: AppColors.red.withValues(alpha: 0.15),
            child: const Icon(Icons.fitness_center, color: AppColors.red),
          ),
          title: Text(w.routineName ?? 'Entrenamiento libre'),
          subtitle: Text(
            [
              if (when != null) sessionDate(when),
              minutesText(w.durationMin),
              '${w.completedSets}/${w.totalSets} series',
            ].join(' · '),
            style: theme.textTheme.bodySmall,
          ),
          trailing: w.perceivedEffort == null
              ? const Icon(Icons.chevron_right)
              : Tooltip(
                  message: 'Esfuerzo percibido',
                  child: Chip(
                    label: Text('${w.perceivedEffort}/10'),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
        ),
      ),
    );
  }
}

/// Detalle de una sesión: series de cada ejercicio.
class SessionSheet extends StatelessWidget {
  const SessionSheet(this.w, {super.key});
  final WorkoutLog w;

  static String setText(SetLog s) {
    if (s.durationSec != null) return '${s.durationSec} s';
    final kg = s.weightKg;
    final weight = kg == null
        ? ''
        : ' × ${kg == kg.roundToDouble() ? kg.toInt() : kg} kg';
    return '${s.reps ?? 0} reps$weight';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final when = w.finishedAt ?? w.startedAt;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          children: [
            Text(
              w.routineName ?? 'Entrenamiento libre',
              style: theme.textTheme.headlineSmall,
            ),
            Text(
              [
                if (when != null) sessionDate(when),
                minutesText(w.durationMin),
                if (w.perceivedEffort != null)
                  'Esfuerzo ${w.perceivedEffort}/10',
              ].join(' · '),
              style: theme.textTheme.bodySmall?.copyWith(color: AppColors.grey),
            ),
            const SizedBox(height: 12),
            for (final e in w.entries) ...[
              const SizedBox(height: 8),
              Text(e.exerciseName, style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final s in e.sets)
                    Chip(
                      avatar: Icon(
                        s.done
                            ? Icons.check_circle
                            : Icons.remove_circle_outline,
                        size: 18,
                        color: s.done ? AppColors.success : AppColors.grey,
                      ),
                      label: Text(
                        setText(s),
                        style: TextStyle(color: s.done ? null : AppColors.grey),
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

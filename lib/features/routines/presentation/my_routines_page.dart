import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/application/auth_controller.dart';
import '../../exercises/domain/exercise_models.dart' show injuryLabels;
import '../../../core/network/api_exception.dart';
import '../../profile/domain/physical_profile.dart';
import '../data/routines_repository.dart';
import '../domain/routine_models.dart';
import 'routine_widgets.dart';

/// Mis rutinas. Las rutinas se calculan con el perfil físico, así que primero
/// se pide completarlo.
class MyRoutinesPage extends ConsumerWidget {
  const MyRoutinesPage({super.key});

  static const maxRoutines = 10;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).value;
    if (user == null) return const Scaffold();
    final profile = user.profile;
    final routines = profile.isComplete
        ? ref.watch(myRoutinesProvider)
        : const AsyncValue<List<RoutineSummary>>.data([]);
    final list = routines.value;
    final canAdd =
        profile.isComplete && list != null && list.length < maxRoutines;

    return Scaffold(
      appBar: AppBar(title: const Text('Mis rutinas')),
      floatingActionButton: canAdd && list.isNotEmpty
          ? FloatingActionButton.extended(
              onPressed: () => context.push(Routes.newRoutine),
              icon: const Icon(Icons.add),
              label: const Text('Nueva rutina'),
            )
          : null,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: RefreshIndicator(
              onRefresh: () => ref.refresh(myRoutinesProvider.future),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                children: !profile.isComplete
                    ? [const _CompleteProfile()]
                    : [
                        _ProfileSummary(profile),
                        const SizedBox(height: 12),
                        const _TemplatesBanner(),
                        const SizedBox(height: 20),
                        ...routines.when(
                          loading: () => const [
                            Padding(
                              padding: EdgeInsets.all(32),
                              child: Center(child: CircularProgressIndicator()),
                            ),
                          ],
                          error: (e, _) => [
                            _RoutinesError(
                              ApiException.from(e),
                              onRetry: () => ref.invalidate(myRoutinesProvider),
                            ),
                          ],
                          data: (items) => items.isEmpty
                              ? [const _NoRoutinesYet()]
                              : [
                                  for (final r in items) ...[
                                    _RoutineCard(r),
                                    const SizedBox(height: 12),
                                  ],
                                  if (items.length >= maxRoutines)
                                    Text(
                                      'Tienes el máximo de $maxRoutines rutinas. '
                                      'Borra alguna para crear otra.',
                                      textAlign: TextAlign.center,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.bodySmall,
                                    ),
                                ],
                        ),
                      ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RoutineCard extends StatelessWidget {
  const _RoutineCard(this.routine);
  final RoutineSummary routine;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = routine;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push(Routes.routine(r.id)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.name, style: theme.textTheme.titleLarge),
                    const SizedBox(height: 6),
                    if (r.muscleGroups.isNotEmpty) ...[
                      Text(
                        r.muscleGroups.map((g) => g.label).join(' · '),
                        key: Key('routine.groups.${r.id}'),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: AppColors.red,
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                    _DaysRow(r.daysOfWeek),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            '${r.exerciseCount} '
                            '${r.exerciseCount == 1 ? 'ejercicio' : 'ejercicios'}'
                            ' · ≈ ${r.estimatedTotalMin} min',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        if (!r.fitsTime) ...[
                          const SizedBox(width: 6),
                          const Icon(
                            Icons.warning_amber_rounded,
                            size: 18,
                            color: AppColors.warning,
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              if (r.thumbnails.isNotEmpty) ...[
                const SizedBox(width: 12),
                SizedBox(
                  width: 56.0 + (r.thumbnails.length - 1) * 22,
                  height: 56,
                  child: Stack(
                    children: [
                      for (var i = r.thumbnails.length - 1; i >= 0; i--)
                        Positioned(
                          left: i * 22.0,
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: theme.colorScheme.surfaceContainerLow,
                                width: 2,
                              ),
                            ),
                            child: ExerciseThumb(
                              url: r.thumbnails[i],
                              size: 52,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const Icon(Icons.chevron_right, color: AppColors.grey),
            ],
          ),
        ),
      ),
    );
  }
}

/// L M X J V S D, con los días de la rutina resaltados.
class _DaysRow extends StatelessWidget {
  const _DaysRow(this.days);
  final List<int> days;

  @override
  Widget build(BuildContext context) {
    if (days.isEmpty) {
      return Text(
        'Sin días fijos',
        style: Theme.of(context).textTheme.bodySmall,
      );
    }
    return Wrap(
      spacing: 3,
      children: [
        for (var d = 1; d <= 7; d++)
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: days.contains(d) ? AppColors.red : Colors.transparent,
              border: Border.all(
                color: days.contains(d) ? AppColors.red : AppColors.grey,
                width: 1,
              ),
            ),
            child: Text(
              weekdayShort[d - 1],
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: days.contains(d) ? Colors.white : AppColors.grey,
              ),
            ),
          ),
      ],
    );
  }
}

class _RoutinesError extends StatelessWidget {
  const _RoutinesError(this.error, {required this.onRetry});
  final ApiException error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final expired = error.code == 'MEMBERSHIP_EXPIRED';
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Icon(
              expired ? Icons.lock_clock_outlined : Icons.cloud_off_outlined,
              size: 44,
              color: expired ? AppColors.warning : AppColors.grey,
            ),
            const SizedBox(height: 12),
            Text(
              error.message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge,
            ),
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
      ),
    );
  }
}

class _CompleteProfile extends StatelessWidget {
  const _CompleteProfile();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Icon(
              Icons.assignment_ind_outlined,
              size: 56,
              color: AppColors.red,
            ),
            const SizedBox(height: 16),
            Text(
              'Antes de armar tu rutina',
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(
              'Cuéntanos sobre ti: con tu edad, medidas, experiencia, objetivo '
              'y tiempo disponible calculamos tus series, repeticiones y '
              'descansos. Toma menos de 2 minutos.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => context.push(Routes.profile),
                icon: const Icon(Icons.arrow_forward),
                label: const Text('Completar mi perfil'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileSummary extends StatelessWidget {
  const _ProfileSummary(this.profile);
  final PhysicalProfile profile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final facts = [
      profile.level!.label,
      profile.goal!.label,
      '${profile.daysPerWeek} días · ${profile.minutesPerSession} min',
      if (profile.injuries.isNotEmpty)
        'Cuidado: ${profile.injuries.map((c) => injuryLabels[c] ?? c).join(', ')}',
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 4, 12),
        child: Row(
          children: [
            const Icon(Icons.person_outline, color: AppColors.red),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 4),
                  Text('Tu perfil', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 2),
                  Text(
                    facts.join(' · '),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: () => context.push(Routes.profile),
              child: const Text('Editar'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Acceso a las rutinas recomendadas (plantillas).
class _TemplatesBanner extends StatelessWidget {
  const _TemplatesBanner();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      key: const Key('routines.templates'),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push(Routes.routineTemplates),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const Icon(Icons.auto_awesome, color: AppColors.green),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Rutinas recomendadas',
                      style: theme.textTheme.titleMedium,
                    ),
                    Text(
                      'Planes basados en la evidencia, adaptados a tu perfil.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}

class _NoRoutinesYet extends StatelessWidget {
  const _NoRoutinesYet();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Icon(
              Icons.calendar_month_outlined,
              size: 44,
              color: AppColors.red,
            ),
            const SizedBox(height: 12),
            Text('Arma tu primera rutina', style: theme.textTheme.titleLarge),
            const SizedBox(height: 6),
            Text(
              'Usa una de las rutinas recomendadas o elige ejercicios del '
              'catálogo; calculamos tus series, repeticiones y descansos '
              'según tu perfil.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => context.push(Routes.newRoutine),
                icon: const Icon(Icons.add),
                label: const Text('Crear rutina'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

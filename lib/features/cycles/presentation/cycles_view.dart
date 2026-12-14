import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../measurements/domain/measurement_models.dart';
import '../../workout/presentation/progress_page.dart'
    show ProgressErrorView, shortDate;
import '../data/cycles_repository.dart';
import '../domain/cycle_models.dart';

/// Pestaña "Ciclos" de Mi progreso: el ciclo en curso y la comparación de los
/// ciclos anteriores, para ver qué rutinas te hacen progresar más.
class CyclesView extends ConsumerWidget {
  const CyclesView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cycles = ref.watch(myCyclesProvider);
    return cycles.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: ProgressErrorView(
          ApiException.from(e),
          onRetry: () => ref.invalidate(myCyclesProvider),
        ),
      ),
      data: (list) {
        final open = list.where((c) => c.isOpen).firstOrNull;
        final best = bestCycleId(list);
        return RefreshIndicator(
          onRefresh: () => ref.refresh(myCyclesProvider.future),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              if (open != null)
                _OpenCycleCard(open)
              else
                _StartCard(hasCycles: list.isNotEmpty),
              // Con un solo ciclo no hay nada que comparar.
              if (list.length > 1 || (list.isNotEmpty && open == null)) ...[
                const SizedBox(height: 24),
                Text(
                  'COMPARAR CICLOS',
                  style: Theme.of(
                    context,
                  ).textTheme.titleMedium?.copyWith(letterSpacing: 1.1),
                ),
                const SizedBox(height: 4),
                Text(
                  'La mejora de fuerza por semana muestra qué rutinas te '
                  'funcionan mejor. Solo se comparan ciclos con buena '
                  'constancia y datos suficientes.',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: AppColors.grey),
                ),
                const SizedBox(height: 12),
                for (final c in list) ...[
                  _CycleRow(c, best: c.id == best),
                  const SizedBox(height: 10),
                ],
              ],
            ],
          ),
        );
      },
    );
  }
}

class _StartCard extends StatelessWidget {
  const _StartCard({required this.hasCycles});
  final bool hasCycles;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const Icon(Icons.loop, size: 40, color: AppColors.red),
            const SizedBox(height: 10),
            Text(
              hasCycles ? 'Empieza otro ciclo' : 'Mide qué rutina te funciona',
              style: theme.textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              'Sigue tus rutinas de 6 a 8 semanas. Al final verás cuánto '
              'subió tu fuerza, cómo cambiaron tus medidas y si conviene '
              'replantear la rutina. Cada cuerpo responde distinto: así '
              'sabrás qué te funciona a ti.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const Key('cycles.start'),
                onPressed: () => context.push(Routes.newCycle),
                icon: const Icon(Icons.play_arrow),
                label: const Text('Iniciar ciclo'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OpenCycleCard extends StatelessWidget {
  const _OpenCycleCard(this.c);
  final CycleSummary c;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final finished = c.status == CycleStatus.finished;
    return Card(
      key: const Key('cycles.open'),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push(Routes.cycle(c.id)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                finished ? 'CICLO TERMINADO' : 'CICLO EN CURSO',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: AppColors.red,
                  letterSpacing: 1.1,
                ),
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  Expanded(
                    child: Text(c.name, style: theme.textTheme.titleLarge),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
              Text(
                c.routineNames.join(' · '),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.grey,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Semana ${c.weekNumber} de ${c.weeks}',
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                  Flexible(
                    child: Text(
                      '${shortDate(c.startDay)} – ${shortDate(c.endDay)}',
                      textAlign: TextAlign.right,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: c.weekNumber / c.weeks,
                  minHeight: 8,
                  color: AppColors.red,
                  backgroundColor: theme.colorScheme.surfaceContainerHighest,
                ),
              ),
              const SizedBox(height: 12),
              _Metrics(c),
              const SizedBox(height: 10),
              VerdictChip(c.verdict),
              if (finished) ...[
                const SizedBox(height: 8),
                Text(
                  'Ciérralo para guardarlo y empezar el siguiente.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Constancia, fuerza por semana y cambio de peso y cintura.
class _Metrics extends StatelessWidget {
  const _Metrics(this.c);
  final CycleSummary c;

  @override
  Widget build(BuildContext context) {
    final weight = c.change(Measure.weight);
    final waist = c.change(Measure.waist);
    return Wrap(
      spacing: 16,
      runSpacing: 8,
      children: [
        _Metric(
          'Constancia',
          c.adherencePct == null ? '—' : '${c.adherencePct} %',
        ),
        _Metric(
          'Fuerza / semana',
          c.avgWeeklyPct == null ? '—' : pctText(c.avgWeeklyPct!, decimals: 2),
        ),
        if (weight != null) _Metric('Peso', weight.text),
        if (waist != null) _Metric('Cintura', waist.text),
      ],
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(color: AppColors.grey),
        ),
        Text(value, style: theme.textTheme.titleMedium),
      ],
    );
  }
}

class VerdictChip extends StatelessWidget {
  const VerdictChip(this.verdict, {super.key});
  final CycleVerdict verdict;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: verdict.color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(verdict.icon, size: 16, color: verdict.color),
          const SizedBox(width: 6),
          Text(
            verdict.label,
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(color: verdict.color),
          ),
        ],
      ),
    );
  }
}

class _CycleRow extends StatelessWidget {
  const _CycleRow(this.c, {required this.best});
  final CycleSummary c;
  final bool best;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      key: Key('cycle.${c.id}'),
      shape: best
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: AppColors.green, width: 1.5),
            )
          : null,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push(Routes.cycle(c.id)),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (best) ...[
                Text(
                  'MAYOR PROGRESO',
                  key: const Key('cycles.best'),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: AppColors.green,
                    letterSpacing: 1.1,
                  ),
                ),
                const SizedBox(height: 2),
              ],
              Row(
                children: [
                  Expanded(
                    child: Text(c.name, style: theme.textTheme.titleMedium),
                  ),
                  VerdictChip(c.verdict),
                ],
              ),
              Text(
                '${shortDate(c.startDay)} – ${shortDate(c.endDay)} · '
                '${c.weeks} semanas'
                '${c.isOpen ? ' · en curso' : ''}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.grey,
                ),
              ),
              Text(
                c.routineNames.join(' · '),
                style: theme.textTheme.bodySmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 10),
              _Metrics(c),
            ],
          ),
        ),
      ),
    );
  }
}

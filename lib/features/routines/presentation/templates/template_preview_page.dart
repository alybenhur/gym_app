import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../cycles/data/cycles_repository.dart';
import '../../data/routines_repository.dart';
import '../../domain/routine_models.dart';
import '../routine_widgets.dart';

final templatePreviewProvider = FutureProvider.autoDispose
    .family<TemplatePreview, String>(
      (ref, slug) =>
          ref.watch(routinesRepositoryProvider).templatePreview(slug),
      retry: (_, _) => null,
    );

/// Una plantilla calculada para el cliente: sus rutinas por día y el volumen
/// semanal por grupo muscular. "Usar esta plantilla" las crea en Mis rutinas.
class TemplatePreviewPage extends ConsumerStatefulWidget {
  const TemplatePreviewPage({super.key, required this.slug});

  final String slug;

  @override
  ConsumerState<TemplatePreviewPage> createState() =>
      _TemplatePreviewPageState();
}

class _TemplatePreviewPageState extends ConsumerState<TemplatePreviewPage> {
  bool _applying = false;

  Future<void> _apply(TemplatePreview p) async {
    var startCycle = true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Usar esta plantilla?'),
        content: StatefulBuilder(
          builder: (context, setLocal) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Se agregarán ${p.routines.length} rutinas a "Mis rutinas": '
                '${p.routines.map((r) => r.name).join(', ')}. '
                'Después puedes editarlas como cualquier otra.',
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                key: const Key('template.startCycle'),
                contentPadding: EdgeInsets.zero,
                value: startCycle,
                onChanged: (v) => setLocal(() => startCycle = v),
                title: const Text('Iniciar un ciclo de 8 semanas'),
                subtitle: const Text(
                  'Para medir al final cuánto te hizo progresar.',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('template.confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Agregar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _applying = true);
    try {
      final ids = await ref
          .read(routinesRepositoryProvider)
          .applyTemplate(widget.slug);
      ref.invalidate(myRoutinesProvider);
      var message = ids.length == 1
          ? 'Se agregó 1 rutina'
          : 'Se agregaron ${ids.length} rutinas';
      if (startCycle) {
        try {
          await ref
              .read(cyclesRepositoryProvider)
              .create(name: p.template.name, routineIds: ids);
          ref.invalidate(myCyclesProvider);
          message += ' y empezó tu ciclo de 8 semanas';
        } on ApiException catch (e) {
          message += '. No se inició el ciclo: ${e.message}';
        }
      }
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
      // Vuelve a "Mis rutinas" conservando la navegación previa (inicio).
      final router = GoRouter.of(context);
      router.pop();
      if (router.canPop()) {
        router.pop();
      } else {
        router.go(Routes.routines);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _applying = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(ApiException.from(e).message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = ref.watch(templatePreviewProvider(widget.slug));
    final p = preview.value;
    return Scaffold(
      appBar: AppBar(title: Text(p?.template.name ?? 'Plantilla')),
      bottomNavigationBar: p == null
          ? null
          : SafeArea(
              child: Container(
                // Fondo propio para que el lema del fondo no quede detrás del botón.
                color: const Color(0xF20B0C0E),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton.icon(
                  key: const Key('template.apply'),
                  onPressed: _applying ? null : () => _apply(p),
                  icon: _applying
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.playlist_add),
                  label: const Text('Usar esta plantilla'),
                ),
              ),
            ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: preview.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        ApiException.from(e).message,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: () => ref.invalidate(
                          templatePreviewProvider(widget.slug),
                        ),
                        child: const Text('Reintentar'),
                      ),
                    ],
                  ),
                ),
              ),
              data: (p) => ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                children: [
                  Text(
                    p.template.description,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _VolumeCard(p),
                  const SizedBox(height: 16),
                  for (final r in p.routines) ...[
                    _DayCard(r),
                    const SizedBox(height: 12),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Series efectivas por semana de cada grupo, frente al rango de referencia.
class _VolumeCard extends StatelessWidget {
  const _VolumeCard(this.p);
  final TemplatePreview p;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rated = p.weeklyVolume.where((v) => v.status != VolumeStatus.na);
    final others = p.weeklyVolume.where((v) => v.status == VolumeStatus.na);
    final top = [
      p.volumeMax * 1.5,
      ...p.weeklyVolume.map((v) => v.sets),
    ].reduce((a, b) => a > b ? a : b);
    return Card(
      key: const Key('template.volume'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Series por semana', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Para tu nivel se recomiendan de ${p.volumeMin} a '
              '${p.volumeMax} series por músculo. Un ejercicio cuenta 1 '
              'serie para el músculo principal y media para los que ayudan.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            for (final v in rated)
              _VolumeRow(
                v,
                max: top,
                rangeMin: p.volumeMin.toDouble(),
                rangeMax: p.volumeMax.toDouble(),
              ),
            if (others.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'También: ${others.map((v) => '${v.group?.label ?? 'Otros'} '
                    '${setsText(v.sets)}').join(' · ')}',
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

class _VolumeRow extends StatelessWidget {
  const _VolumeRow(
    this.v, {
    required this.max,
    required this.rangeMin,
    required this.rangeMax,
  });

  final WeeklyVolume v;
  final double max;
  final double rangeMin;
  final double rangeMax;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (color, note) = switch (v.status) {
      VolumeStatus.low => (AppColors.warning, 'Bajo'),
      VolumeStatus.high => (AppColors.warning, 'Alto'),
      _ => (AppColors.green, null),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          SizedBox(
            width: 104,
            child: Text(
              v.group?.label ?? 'Otros',
              style: theme.textTheme.bodySmall,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, c) {
                final w = c.maxWidth;
                return SizedBox(
                  height: 14,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: Container(
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(7),
                          ),
                        ),
                      ),
                      // Rango recomendado.
                      Positioned(
                        left: w * rangeMin / max,
                        width: w * (rangeMax - rangeMin) / max,
                        top: 0,
                        bottom: 0,
                        child: Container(
                          color: AppColors.green.withValues(alpha: 0.18),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        top: 3,
                        bottom: 3,
                        width: (w * v.sets / max).clamp(4, w),
                        child: Container(
                          decoration: BoxDecoration(
                            color: color,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          SizedBox(
            width: 74,
            child: Text(
              note == null ? setsText(v.sets) : '${setsText(v.sets)} · $note',
              textAlign: TextAlign.right,
              style: theme.textTheme.bodySmall?.copyWith(
                color: note == null ? null : AppColors.warning,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DayCard extends StatelessWidget {
  const _DayCard(this.r);
  final TemplateRoutine r;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      key: Key('template.day.${r.name}'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(r.name, style: theme.textTheme.titleLarge),
                ),
                Text(
                  '≈ ${r.plan.estimatedTotalMin} min',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.grey,
                  ),
                ),
              ],
            ),
            Text(
              '${daysText(r.daysOfWeek)} · ${r.focus}',
              style: theme.textTheme.bodySmall?.copyWith(color: AppColors.red),
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < r.exercises.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    ExerciseThumb(
                      url: r.exercises[i].thumbnailUrl,
                      group: r.exercises[i].group,
                      size: 44,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        r.exercises[i].name,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (i < r.plan.exercises.length)
                      Text(
                        r.plan.exercises[i].volumeText,
                        style: theme.textTheme.titleSmall,
                      ),
                  ],
                ),
              ),
            if (r.skipped.isNotEmpty) ...[
              const SizedBox(height: 6),
              WarningLines(r.skipped),
            ],
          ],
        ),
      ),
    );
  }
}

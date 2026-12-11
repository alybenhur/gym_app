import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../data/routines_repository.dart';
import '../domain/routine_models.dart';
import 'routine_widgets.dart';

/// Detalle de una rutina: ejercicios con su prescripción y animación.
class RoutineDetailPage extends ConsumerStatefulWidget {
  const RoutineDetailPage({super.key, required this.routineId});

  final String routineId;

  @override
  ConsumerState<RoutineDetailPage> createState() => _RoutineDetailPageState();
}

class _RoutineDetailPageState extends ConsumerState<RoutineDetailPage> {
  RoutineDetail? _routine;
  String? _error;
  bool _busy = false;

  RoutinesRepository get _repo => ref.read(routinesRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final r = await _repo.get(widget.routineId);
      if (mounted) setState(() => _routine = r);
    } catch (e) {
      if (mounted) setState(() => _error = ApiException.from(e).message);
    }
  }

  Future<void> _run(Future<RoutineDetail?> Function() action) async {
    setState(() => _busy = true);
    try {
      final r = await action();
      ref.invalidate(myRoutinesProvider);
      if (mounted && r != null) setState(() => _routine = r);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(ApiException.from(e).message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _start() async {
    final saved = await context.push<bool>(Routes.workout(widget.routineId));
    if (saved == true && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Entrenamiento guardado')));
    }
  }

  Future<void> _edit() async {
    final changed = await context.push<bool>(
      Routes.editRoutine(widget.routineId),
    );
    if (changed == true) await _load();
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Borrar esta rutina?'),
        content: Text('"${_routine?.name}" se borrará y no se puede deshacer.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Borrar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await _repo.delete(widget.routineId);
      ref.invalidate(myRoutinesProvider);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(ApiException.from(e).message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _routine;
    return Scaffold(
      appBar: AppBar(
        title: Text(r?.name ?? 'Rutina'),
        actions: [
          if (r != null) ...[
            IconButton(
              tooltip: 'Editar',
              onPressed: _busy ? null : _edit,
              icon: const Icon(Icons.edit_outlined),
            ),
            IconButton(
              tooltip: 'Borrar',
              onPressed: _busy ? null : _delete,
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ],
      ),
      bottomNavigationBar: r == null || r.items.every((i) => i.exercise == null)
          ? null
          : ColoredBox(
              color: const Color(0xF20B0C0E),
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: FilledButton.icon(
                    key: const Key('routine.start'),
                    onPressed: _busy ? null : _start,
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Empezar entrenamiento'),
                  ),
                ),
              ),
            ),
      body: SafeArea(
        child: r == null
            ? Center(
                child: _error == null
                    ? const CircularProgressIndicator()
                    : Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_error!, textAlign: TextAlign.center),
                            const SizedBox(height: 12),
                            OutlinedButton(
                              onPressed: _load,
                              child: const Text('Reintentar'),
                            ),
                          ],
                        ),
                      ),
              )
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                      children: [
                        _Overview(r),
                        if (r.outdated) ...[
                          const SizedBox(height: 12),
                          _OutdatedBanner(
                            busy: _busy,
                            onRecalculate: () =>
                                _run(() => _repo.recalculate(widget.routineId)),
                          ),
                        ],
                        if (r.notes?.isNotEmpty ?? false) ...[
                          const SizedBox(height: 12),
                          Card(
                            child: ListTile(
                              leading: const Icon(
                                Icons.sticky_note_2_outlined,
                                color: AppColors.red,
                              ),
                              title: Text(r.notes!),
                            ),
                          ),
                        ],
                        const SizedBox(height: 20),
                        Text(
                          'CALENTAMIENTO: ${r.warmupMin} MIN',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(
                                color: AppColors.grey,
                                fontSize: 16,
                                letterSpacing: 1.1,
                              ),
                        ),
                        const SizedBox(height: 12),
                        ..._sections(r),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

/// Ejercicios por grupo muscular, numerados en el orden en que se hacen.
List<Widget> _sections(RoutineDetail r) {
  var n = 0;
  return [
    for (final s in muscleSections(r.items, (i) => i.exercise?.group)) ...[
      MuscleSectionHeader(
        group: s.group,
        count: s.items.length,
        minutes:
            (s.items.fold(0, (t, i) => t + i.prescription.estimatedSec) / 60)
                .ceil(),
      ),
      for (final item in s.items) ...[
        _ExerciseCard(index: n++, item: item),
        const SizedBox(height: 10),
      ],
    ],
  ];
}

class _Overview extends StatelessWidget {
  const _Overview(this.r);
  final RoutineDetail r;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.event_outlined,
                  size: 20,
                  color: AppColors.red,
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(daysText(r.daysOfWeek))),
                Text(
                  '${r.items.length} '
                  '${r.items.length == 1 ? 'ejercicio' : 'ejercicios'}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            TimeBudgetBar(
              estimatedMin: r.estimatedTotalMin,
              availableMin: r.availableMin,
            ),
            for (final a in r.adjustments)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  a,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: r.fitsTime ? AppColors.grey : AppColors.warning,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _OutdatedBanner extends StatelessWidget {
  const _OutdatedBanner({required this.busy, required this.onRecalculate});
  final bool busy;
  final VoidCallback onRecalculate;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.6)),
      ),
      child: Row(
        children: [
          const Icon(Icons.update, color: AppColors.warning),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'Tu perfil o las reglas del gimnasio cambiaron. '
              'Recalcula para actualizar series y descansos.',
            ),
          ),
          TextButton(
            onPressed: busy ? null : onRecalculate,
            child: const Text('Recalcular'),
          ),
        ],
      ),
    );
  }
}

class _ExerciseCard extends StatelessWidget {
  const _ExerciseCard({required this.index, required this.item});
  final int index;
  final RoutineItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final e = item.exercise;
    final p = item.prescription;
    final details = [p.restText, ?p.tempoText];
    return Opacity(
      opacity: p.blocked ? 0.55 : 1,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          // Ver la animación y la técnica del ejercicio.
          onTap: e == null ? null : () => context.push('/exercises/${e.id}'),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExerciseThumb(url: e?.thumbnailUrl, group: e?.group, size: 72),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${index + 1}. ${e?.name ?? 'Ejercicio no disponible'}',
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            p.blocked ? 'No incluido' : p.volumeText,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              color: AppColors.red,
                            ),
                          ),
                          if (p.customized) const TagChip('Ajustado'),
                        ],
                      ),
                      Text(
                        details.join(' · '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      WarningLines(p.warnings),
                    ],
                  ),
                ),
                if (e != null)
                  const Padding(
                    padding: EdgeInsets.only(top: 24),
                    child: Icon(
                      Icons.play_circle_outline,
                      color: AppColors.grey,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

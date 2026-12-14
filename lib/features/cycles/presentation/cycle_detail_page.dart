import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../measurements/domain/measurement_models.dart' show formatNumber;
import '../../../core/router/app_router.dart';
import '../../routines/data/routines_repository.dart';
import '../../routines/presentation/routine_widgets.dart' show ExerciseThumb;
import '../../workout/presentation/progress_page.dart' show shortDate;
import '../data/cycles_repository.dart';
import '../domain/cycle_models.dart';
import 'cycles_view.dart' show VerdictChip;

/// Informe de un ciclo: veredicto, constancia, fuerza y medidas.
class CycleDetailPage extends ConsumerStatefulWidget {
  const CycleDetailPage({super.key, required this.cycleId});

  final String cycleId;

  @override
  ConsumerState<CycleDetailPage> createState() => _CycleDetailPageState();
}

class _CycleDetailPageState extends ConsumerState<CycleDetailPage> {
  CycleDetail? _cycle;
  String? _error;
  bool _busy = false;

  CyclesRepository get _repo => ref.read(cyclesRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final c = await _repo.get(widget.cycleId);
      if (mounted) setState(() => _cycle = c);
    } catch (e) {
      if (mounted) setState(() => _error = ApiException.from(e).message);
    }
  }

  Future<void> _close() async {
    // null: canceló; '' o texto: confirmó (con nota opcional).
    final note = await showDialog<String>(
      context: context,
      builder: (_) => const _CloseDialog(),
    );
    if (note == null) return;
    await _run(
      () => _repo.close(widget.cycleId, notes: note.isEmpty ? null : note),
    );
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Borrar el ciclo?'),
        content: const Text(
          'Se borra solo el ciclo. Tus entrenamientos y medidas no se tocan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('cycle.confirmDelete'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Borrar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await _repo.delete(widget.cycleId);
      ref.invalidate(myCyclesProvider);
      if (mounted) context.pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(ApiException.from(e).message)));
    }
  }

  Future<void> _apply(CycleSuggestion s) async {
    final action = s.action;
    if (action is OpenTemplatesAction) {
      context.push(Routes.routineTemplates);
      return;
    }
    final detail = switch (action) {
      AddSetAction(:final routineName, :final fromSets, :final toSets) =>
        'En "$routineName" pasa de $fromSets a $toSets series.',
      SwapAction(:final routineName, :final replacementName) =>
        'En "$routineName" se usará $replacementName.',
      _ => '',
    };
    final open = _cycle?.summary.isOpen ?? false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.title),
        content: Text(
          '$detail Las series y descansos se recalculan con tu perfil.'
          '${open ? '\n\nPara medir el efecto del cambio, cierra este ciclo '
                    'y empieza uno nuevo.' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('suggestion.confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Aplicar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _run(() => _repo.applySuggestion(widget.cycleId, s.id));
    if (!mounted) return;
    ref.invalidate(myRoutinesProvider);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Cambio aplicado a tu rutina')),
    );
  }

  Future<void> _run(Future<CycleDetail> Function() action) async {
    setState(() => _busy = true);
    try {
      final c = await action();
      ref.invalidate(myCyclesProvider);
      if (mounted) setState(() => _cycle = c);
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

  @override
  Widget build(BuildContext context) {
    final c = _cycle;
    return Scaffold(
      appBar: AppBar(
        title: Text(c?.summary.name ?? 'Ciclo'),
        actions: [
          if (c != null)
            IconButton(
              key: const Key('cycle.delete'),
              tooltip: 'Borrar ciclo',
              onPressed: _busy ? null : _delete,
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
      bottomNavigationBar: c == null || !c.summary.isOpen
          ? null
          : ColoredBox(
              color: const Color(0xF20B0C0E),
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: OutlinedButton.icon(
                    key: const Key('cycle.close'),
                    onPressed: _busy ? null : _close,
                    icon: const Icon(Icons.flag_outlined),
                    label: const Text('Cerrar ciclo'),
                  ),
                ),
              ),
            ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: c == null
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
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                      children: [
                        _Header(c),
                        const SizedBox(height: 12),
                        _VerdictCard(c),
                        if (c.suggestions.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          _SuggestionsCard(c, busy: _busy, onApply: _apply),
                        ],
                        const SizedBox(height: 12),
                        _AdherenceCard(c),
                        const SizedBox(height: 12),
                        _StrengthCard(c),
                        const SizedBox(height: 12),
                        _MeasuresCard(c),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _CloseDialog extends StatefulWidget {
  const _CloseDialog();

  @override
  State<_CloseDialog> createState() => _CloseDialogState();
}

class _CloseDialogState extends State<_CloseDialog> {
  final _notes = TextEditingController();

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('¿Cerrar el ciclo?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Se guarda con los resultados de hoy para compararlo con los '
              'siguientes ciclos.',
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('cycle.closeNotes'),
              controller: _notes,
              maxLength: 300,
              decoration: const InputDecoration(
                labelText: 'Nota (opcional)',
                hintText: '¿Cómo te sentiste?',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('cycle.confirmClose'),
          onPressed: () => Navigator.pop(context, _notes.text.trim()),
          child: const Text('Cerrar ciclo'),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.c);
  final CycleDetail c;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = c.summary;
    final status = switch (s.status) {
      CycleStatus.active => 'Semana ${s.weekNumber} de ${s.weeks}',
      CycleStatus.finished => 'Terminó · ${s.weeks} semanas',
      CycleStatus.closed => 'Cerrado · ${s.weeks} semanas',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${shortDate(s.startDay)} – ${shortDate(s.endDay)} · $status',
          style: theme.textTheme.titleSmall,
        ),
        const SizedBox(height: 2),
        Text(
          s.routineNames.join(' · '),
          style: theme.textTheme.bodySmall?.copyWith(color: AppColors.red),
        ),
        if (c.notes != null) ...[
          const SizedBox(height: 6),
          Text('“${c.notes}”', style: theme.textTheme.bodyMedium),
        ],
      ],
    );
  }
}

class _VerdictCard extends StatelessWidget {
  const _VerdictCard(this.c);
  final CycleDetail c;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final v = c.summary.verdict;
    return Card(
      key: const Key('cycle.verdict'),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: v.color.withValues(alpha: 0.6)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            VerdictChip(v),
            const SizedBox(height: 10),
            Text(c.message, style: theme.textTheme.bodyMedium),
          ],
        ),
      ),
    );
  }
}

class _SuggestionsCard extends StatelessWidget {
  const _SuggestionsCard(this.c, {required this.busy, required this.onApply});
  final CycleDetail c;
  final bool busy;
  final ValueChanged<CycleSuggestion> onApply;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      key: const Key('cycle.suggestions'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Qué ajustar', style: theme.textTheme.titleMedium),
            const SizedBox(height: 2),
            Text(
              'Según tus resultados. Cada cuerpo responde distinto: prueba un '
              'cambio a la vez y mide en el siguiente ciclo.',
              style: theme.textTheme.bodySmall?.copyWith(color: AppColors.grey),
            ),
            for (final s in c.suggestions)
              Padding(
                key: Key('suggestion.${s.kind.code}'),
                padding: const EdgeInsets.only(top: 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(s.kind.icon, color: AppColors.red, size: 22),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s.title, style: theme.textTheme.titleSmall),
                          const SizedBox(height: 2),
                          Text(s.message, style: theme.textTheme.bodyMedium),
                          if (s.action != null)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton(
                                key: Key('suggestion.apply.${s.id}'),
                                style: TextButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                ),
                                onPressed: busy ? null : () => onApply(s),
                                child: Text(
                                  s.changesRoutine
                                      ? 'Aplicar a la rutina'
                                      : 'Ver rutinas recomendadas',
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _AdherenceCard extends StatelessWidget {
  const _AdherenceCard(this.c);
  final CycleDetail c;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pct = c.summary.adherencePct;
    final good = pct != null && pct >= 70;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('Constancia', style: theme.textTheme.titleMedium),
                const Spacer(),
                Text(
                  pct == null ? '—' : '$pct %',
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: good ? AppColors.green : AppColors.warning,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: c.plannedSessions == 0
                    ? 0
                    : (c.sessions / c.plannedSessions).clamp(0, 1),
                minHeight: 8,
                color: good ? AppColors.green : AppColors.warning,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${c.sessions} de ${c.plannedSessions} sesiones planeadas, '
              'según los días de tus rutinas.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _StrengthCard extends StatelessWidget {
  const _StrengthCard(this.c);
  final CycleDetail c;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = c.summary;
    return Card(
      key: const Key('cycle.strength'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Fuerza (1RM estimado)',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                if (s.avgWeeklyPct != null)
                  Text(
                    '${pctText(s.avgWeeklyPct!, decimals: 2)} / sem',
                    style: theme.textTheme.titleMedium,
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Para tu nivel se espera cerca de '
              '${pctText(s.expectedWeeklyPct, decimals: 2)} por semana. '
              'Es una referencia: cada persona responde distinto.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            if (c.exercises.isEmpty)
              Text(
                'Aún no hay pesos de dos semanas distintas en los ejercicios '
                'de este ciclo.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.grey,
                ),
              ),
            for (final e in c.exercises)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    ExerciseThumb(url: e.thumbnailUrl, size: 40),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(e.name, style: theme.textTheme.bodyMedium),
                          Text(
                            '${formatNumber(e.firstKg)} → '
                            '${formatNumber(e.lastKg)} kg',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.grey,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      pctText(e.changePct),
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: e.changePct >= 2.5
                            ? AppColors.green
                            : e.changePct <= -2.5
                            ? AppColors.red
                            : null,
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

class _MeasuresCard extends StatelessWidget {
  const _MeasuresCard(this.c);
  final CycleDetail c;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final changes = c.summary.measureChanges;
    return Card(
      key: const Key('cycle.measures'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Medidas', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            if (changes.isEmpty)
              Text(
                'Registra tus medidas al inicio y al final del ciclo para '
                'ver cómo cambiaron.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.grey,
                ),
              )
            else ...[
              if (c.measuresFrom != null && c.measuresTo != null)
                Text(
                  'Del ${shortDate(c.measuresFrom!)} al '
                  '${shortDate(c.measuresTo!)}',
                  style: theme.textTheme.bodySmall,
                ),
              const SizedBox(height: 6),
              for (final m in changes)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Expanded(child: Text(m.measure.label)),
                      Text(
                        '${formatNumber(m.from)} → ${formatNumber(m.to)} '
                        '${m.measure.unit}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.grey,
                        ),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 84,
                        child: Text(
                          m.text,
                          textAlign: TextAlign.right,
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                    ],
                  ),
                ),
              if (c.bodyReading != null) ...[
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.lightbulb_outline,
                      size: 18,
                      color: AppColors.green,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        c.bodyReading!,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

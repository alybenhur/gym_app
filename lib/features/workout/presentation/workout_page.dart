import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../exercises/presentation/exercise_animation.dart';
import '../../routines/data/routines_repository.dart';
import '../../routines/presentation/routine_widgets.dart';
import '../data/workouts_repository.dart';
import '../domain/workout_models.dart';

/// Reloj de la sesión; se puede reemplazar en pruebas.
final workoutClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// Modo entrenamiento: sigue la rutina ejercicio por ejercicio, marca las
/// series y descansa con temporizador. Al terminar guarda la sesión.
class WorkoutPage extends ConsumerStatefulWidget {
  const WorkoutPage({super.key, required this.routineId});

  final String routineId;

  @override
  ConsumerState<WorkoutPage> createState() => _WorkoutPageState();
}

class _WorkoutPageState extends ConsumerState<WorkoutPage> {
  WorkoutSession? _session;
  String? _error;
  int _index = 0;
  final _pages = PageController();

  Timer? _ticker;
  Duration _elapsed = Duration.zero;

  /// Descanso en curso (segundos que faltan); null si no hay descanso.
  int? _restLeft;

  /// Serie por tiempo en curso: (ejercicio, serie, segundos que faltan).
  (int, int, int)? _hold;

  bool _saving = false;

  DateTime _now() => ref.read(workoutClockProvider)();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _pages.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      // Las dos peticiones van en paralelo.
      final routine = ref
          .read(routinesRepositoryProvider)
          .get(widget.routineId);
      final last = ref.read(workoutsRepositoryProvider).last(widget.routineId);
      final session = WorkoutSession.start(await routine, await last, _now());
      if (!mounted) return;
      setState(() => _session = session);
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    } catch (e) {
      if (mounted) setState(() => _error = ApiException.from(e).message);
    }
  }

  /// Cada segundo: reloj de la sesión, descanso y serie por tiempo.
  void _tick() {
    final s = _session;
    if (s == null || !mounted) return;
    setState(() {
      _elapsed = _now().difference(s.startedAt);
      if (_restLeft case final left?) {
        if (left <= 1) {
          _restLeft = null;
          HapticFeedback.heavyImpact();
        } else {
          _restLeft = left - 1;
        }
      }
      if (_hold case (final e, final set, final left)) {
        if (left <= 1) {
          _hold = null;
          HapticFeedback.heavyImpact();
          _complete(e, set);
        } else {
          _hold = (e, set, left - 1);
        }
      }
    });
  }

  /// Marca la serie como hecha y arranca el descanso (salvo en la última serie
  /// del último ejercicio).
  void _complete(int exercise, int set) {
    final s = _session!;
    final ex = s.exercises[exercise];
    ex.sets[set].done = true;
    final lastOfAll = exercise == s.exercises.length - 1 && ex.finished;
    final rest = ex.prescription.restSec;
    _restLeft = !lastOfAll && rest > 0 ? rest : null;
  }

  void _toggleSet(int exercise, int set) {
    final draft = _session!.exercises[exercise].sets[set];
    setState(() {
      if (draft.done) {
        draft.done = false;
        _restLeft = null;
      } else {
        HapticFeedback.selectionClick();
        _complete(exercise, set);
      }
    });
  }

  void _startHold(int exercise, int set) {
    final draft = _session!.exercises[exercise].sets[set];
    setState(() {
      _restLeft = null;
      _hold = (exercise, set, draft.durationSec ?? 30);
    });
  }

  void _goTo(int index) {
    setState(() => _index = index);
    _pages.animateToPage(
      index,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  Future<bool> _confirmExit() async {
    final s = _session;
    if (s == null || s.doneSets == 0) return true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Salir del entrenamiento?'),
        content: const Text('Las series que marcaste no se guardarán.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Seguir entrenando'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Salir'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _finish() async {
    final s = _session!;
    final effort = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _FinishSheet(
        elapsed: _elapsed,
        doneSets: s.doneSets,
        totalSets: s.totalSets,
      ),
    );
    if (effort == null || !mounted) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(workoutsRepositoryProvider)
          .save(s.toJson(finishedAt: _now(), perceivedEffort: effort));
      _ticker?.cancel();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          icon: const Icon(
            Icons.emoji_events_outlined,
            size: 48,
            color: AppColors.success,
          ),
          title: const Text('¡Buen trabajo!'),
          content: Text(
            'Completaste ${s.doneSets} de ${s.totalSets} series en '
            '${_format(_elapsed)}.',
            textAlign: TextAlign.center,
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Listo'),
            ),
          ],
        ),
      );
      if (mounted) context.pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(ApiException.from(e).message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _session;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmExit() && context.mounted) context.pop();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Salir',
            icon: const Icon(Icons.close),
            onPressed: () async {
              if (await _confirmExit() && context.mounted) context.pop();
            },
          ),
          title: Text(s?.routine.name ?? 'Entrenamiento'),
          actions: [
            if (s != null)
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Center(
                  child: Text(
                    _format(_elapsed),
                    key: const Key('workout.elapsed'),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
          ],
          bottom: s == null
              ? null
              : PreferredSize(
                  preferredSize: const Size.fromHeight(4),
                  child: LinearProgressIndicator(
                    value: s.totalSets == 0 ? 0 : s.doneSets / s.totalSets,
                    color: AppColors.success,
                    backgroundColor: Theme.of(
                      context,
                    ).colorScheme.surfaceContainerHighest,
                  ),
                ),
        ),
        body: SafeArea(
          child: s == null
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
              : s.exercises.isEmpty
              ? const Center(child: Text('Esta rutina no tiene ejercicios'))
              : PageView.builder(
                  controller: _pages,
                  itemCount: s.exercises.length,
                  onPageChanged: (i) => setState(() => _index = i),
                  itemBuilder: (context, i) => _ExerciseStep(
                    index: i,
                    count: s.exercises.length,
                    draft: s.exercises[i],
                    hold: _hold,
                    onToggle: (set) => _toggleSet(i, set),
                    onStartHold: (set) => _startHold(i, set),
                    onChanged: () => setState(() {}),
                  ),
                ),
        ),
        bottomNavigationBar: s == null || s.exercises.isEmpty
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_restLeft != null) ...[
                        _RestPanel(
                          left: _restLeft!,
                          onAdd: () =>
                              setState(() => _restLeft = _restLeft! + 15),
                          onSubtract: () => setState(
                            () => _restLeft = (_restLeft! - 15).clamp(1, 3600),
                          ),
                          onSkip: () => setState(() => _restLeft = null),
                        ),
                        const SizedBox(height: 10),
                      ],
                      _navigation(s),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _navigation(WorkoutSession s) {
    final last = _index == s.exercises.length - 1;
    final current = s.exercises[_index];
    return Row(
      children: [
        if (_index > 0) ...[
          Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size(64, 52)),
              onPressed: () => _goTo(_index - 1),
              child: const Text('Anterior'),
            ),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          flex: 2,
          child: last
              ? FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.success,
                    foregroundColor: Colors.black,
                  ),
                  onPressed: _saving ? null : _finish,
                  icon: _saving
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        )
                      : const Icon(Icons.flag),
                  label: const Text('Terminar'),
                )
              : FilledButton(
                  onPressed: () => _goTo(_index + 1),
                  style: current.finished
                      ? null
                      : FilledButton.styleFrom(
                          backgroundColor: Theme.of(
                            context,
                          ).colorScheme.surfaceContainerHighest,
                        ),
                  child: Text(
                    current.finished
                        ? 'Siguiente ejercicio'
                        : 'Saltar ejercicio',
                  ),
                ),
        ),
      ],
    );
  }
}

String _format(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}

/// Un ejercicio: animación, prescripción y series.
class _ExerciseStep extends StatelessWidget {
  const _ExerciseStep({
    required this.index,
    required this.count,
    required this.draft,
    required this.hold,
    required this.onToggle,
    required this.onStartHold,
    required this.onChanged,
  });

  final int index;
  final int count;
  final ExerciseDraft draft;
  final (int, int, int)? hold;
  final ValueChanged<int> onToggle;
  final ValueChanged<int> onStartHold;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final e = draft.item.exercise!;
    final p = draft.prescription;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Text(
          '${e.group?.label.toUpperCase() ?? 'EJERCICIO'} · '
          '${index + 1} DE $count',
          style: theme.textTheme.labelLarge?.copyWith(
            color: AppColors.red,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 4),
        Text(e.name, style: theme.textTheme.headlineSmall),
        const SizedBox(height: 12),
        if (e.animationUrl != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: AspectRatio(
              aspectRatio: 16 / 10,
              child: ExerciseAnimation(url: e.animationUrl!),
            ),
          )
        else
          Center(child: ExerciseThumb(group: e.group, size: 96)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              p.volumeText,
              style: theme.textTheme.headlineSmall?.copyWith(
                color: AppColors.red,
              ),
            ),
            Text(
              [p.restText, ?p.tempoText].join(' · '),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        WarningLines(p.warnings),
        const SizedBox(height: 16),
        for (final (i, set) in draft.sets.indexed)
          _SetRow(
            number: i + 1,
            set: set,
            byTime: draft.byTime,
            holdLeft: switch (hold) {
              (final ex, final s, final left) when ex == index && s == i =>
                left,
              _ => null,
            },
            onToggle: () => onToggle(i),
            onStartHold: () => onStartHold(i),
            onChanged: onChanged,
          ),
      ],
    );
  }
}

class _SetRow extends StatelessWidget {
  const _SetRow({
    required this.number,
    required this.set,
    required this.byTime,
    required this.holdLeft,
    required this.onToggle,
    required this.onStartHold,
    required this.onChanged,
  });

  final int number;
  final SetDraft set;
  final bool byTime;
  final int? holdLeft;
  final VoidCallback onToggle;
  final VoidCallback onStartHold;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final done = set.done;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
      decoration: BoxDecoration(
        color: done
            ? AppColors.success.withValues(alpha: 0.14)
            : theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: done
              ? AppColors.success.withValues(alpha: 0.6)
              : theme.colorScheme.outlineVariant,
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 64,
            child: Text('Serie $number', style: theme.textTheme.titleSmall),
          ),
          if (byTime)
            Expanded(
              child: holdLeft != null
                  ? Text(
                      '$holdLeft s',
                      key: Key('workout.hold.$number'),
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: AppColors.red,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    )
                  : Row(
                      children: [
                        Text(
                          '${set.durationSec ?? 0} s',
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(width: 8),
                        if (!done)
                          TextButton.icon(
                            onPressed: onStartHold,
                            icon: const Icon(Icons.play_arrow),
                            label: const Text('Iniciar'),
                          ),
                      ],
                    ),
            )
          else ...[
            _MiniStepper(
              key: Key('workout.reps.$number'),
              value: set.reps ?? 0,
              suffix: 'reps',
              onChanged: (v) {
                set.reps = v;
                onChanged();
              },
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _WeightField(
                key: Key('workout.kg.$number'),
                value: set.weightKg,
                onChanged: (v) {
                  set.weightKg = v;
                  onChanged();
                },
              ),
            ),
          ],
          IconButton(
            key: Key('workout.done.$number'),
            tooltip: done ? 'Desmarcar serie' : 'Marcar serie hecha',
            onPressed: onToggle,
            icon: Icon(
              done ? Icons.check_circle : Icons.radio_button_unchecked,
              size: 32,
              color: done ? AppColors.success : AppColors.grey,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniStepper extends StatelessWidget {
  const _MiniStepper({
    super.key,
    required this.value,
    required this.suffix,
    required this.onChanged,
  });

  final int value;
  final String suffix;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkResponse(
          onTap: value > 0 ? () => onChanged(value - 1) : null,
          radius: 18,
          child: const Padding(
            padding: EdgeInsets.all(4),
            child: Icon(Icons.remove, size: 18),
          ),
        ),
        SizedBox(
          width: 44,
          child: Column(
            children: [
              Text('$value', style: theme.textTheme.titleMedium),
              Text(suffix, style: theme.textTheme.labelSmall),
            ],
          ),
        ),
        InkResponse(
          onTap: value < 100 ? () => onChanged(value + 1) : null,
          radius: 18,
          child: const Padding(
            padding: EdgeInsets.all(4),
            child: Icon(Icons.add, size: 18),
          ),
        ),
      ],
    );
  }
}

/// Peso en kg (opcional, con decimales).
class _WeightField extends StatefulWidget {
  const _WeightField({super.key, required this.value, required this.onChanged});

  final double? value;
  final ValueChanged<double?> onChanged;

  @override
  State<_WeightField> createState() => _WeightFieldState();
}

class _WeightFieldState extends State<_WeightField> {
  late final _controller = TextEditingController(text: _fmt(widget.value));

  static String _fmt(double? v) => v == null
      ? ''
      : (v == v.roundToDouble() ? v.toInt().toString() : v.toString());

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
        LengthLimitingTextInputFormatter(5),
      ],
      textAlign: TextAlign.center,
      decoration: const InputDecoration(
        isDense: true,
        hintText: 'kg',
        suffixText: 'kg',
        contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      ),
      onChanged: (t) {
        final v = double.tryParse(t.trim().replaceAll(',', '.'));
        widget.onChanged(v != null && v >= 0 && v <= 500 ? v : null);
      },
    );
  }
}

class _RestPanel extends StatelessWidget {
  const _RestPanel({
    required this.left,
    required this.onAdd,
    required this.onSubtract,
    required this.onSkip,
  });

  final int left;
  final VoidCallback onAdd;
  final VoidCallback onSubtract;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: const Key('workout.rest'),
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      decoration: BoxDecoration(
        color: AppColors.red.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.red.withValues(alpha: 0.6)),
      ),
      child: Row(
        children: [
          const Icon(Icons.hourglass_bottom, color: AppColors.red),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Descanso', style: theme.textTheme.labelLarge),
                Text(
                  _format(Duration(seconds: left)),
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          TextButton(onPressed: onSubtract, child: const Text('−15 s')),
          TextButton(onPressed: onAdd, child: const Text('+15 s')),
          TextButton(onPressed: onSkip, child: const Text('Saltar')),
        ],
      ),
    );
  }
}

/// Resumen y esfuerzo percibido; devuelve el esfuerzo (1–10) al guardar.
class _FinishSheet extends StatefulWidget {
  const _FinishSheet({
    required this.elapsed,
    required this.doneSets,
    required this.totalSets,
  });

  final Duration elapsed;
  final int doneSets;
  final int totalSets;

  @override
  State<_FinishSheet> createState() => _FinishSheetState();
}

class _FinishSheetState extends State<_FinishSheet> {
  double _effort = 6;

  static const _labels = {
    1: 'Muy fácil',
    3: 'Fácil',
    5: 'Moderado',
    7: 'Duro',
    9: 'Muy duro',
    10: 'Máximo',
  };

  String get _label {
    final v = _effort.round();
    return _labels.entries.lastWhere((e) => e.key <= v).value;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Terminar entrenamiento',
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _Stat(_format(widget.elapsed), 'Duración'),
                _Stat(
                  '${widget.doneSets}/${widget.totalSets}',
                  'Series hechas',
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              '¿Qué tan duro fue? ${_effort.round()} · $_label',
              style: theme.textTheme.titleMedium,
            ),
            Slider(
              value: _effort,
              min: 1,
              max: 10,
              divisions: 9,
              label: '${_effort.round()}',
              onChanged: (v) => setState(() => _effort = v),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () => Navigator.pop(context, _effort.round()),
              child: const Text('Guardar entrenamiento'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label);
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Column(
        children: [
          Text(value, style: theme.textTheme.headlineMedium),
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

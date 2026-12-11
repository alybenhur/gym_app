import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/auth_layout.dart';
import '../../../shared/widgets/client_backdrop.dart';
import '../../exercises/domain/exercise_models.dart';
import '../data/routines_repository.dart';
import '../domain/routine_models.dart';
import 'exercise_picker_page.dart';
import 'routine_widgets.dart';

/// Crear o editar una rutina. Cada cambio en los ejercicios se calcula en vivo
/// con el motor del servidor (series, repeticiones, descansos y tiempo total).
class RoutineEditorPage extends ConsumerStatefulWidget {
  const RoutineEditorPage({super.key, this.routineId});

  /// null: rutina nueva.
  final String? routineId;

  @override
  ConsumerState<RoutineEditorPage> createState() => _RoutineEditorPageState();
}

class _RoutineEditorPageState extends ConsumerState<RoutineEditorPage> {
  final _name = TextEditingController();
  final _nameFocus = FocusNode();
  final _scroll = ScrollController();
  final _notes = TextEditingController();

  /// Se muestra al intentar guardar sin nombre.
  String? _nameError;
  final Set<int> _days = {};
  List<DraftItem> _items = [];

  RoutinePlan? _plan;
  bool _calculating = false;
  String? _planError;
  int _planRequest = 0;
  Timer? _debounce;

  bool _loading = false;
  bool _saving = false;
  String? _error;

  bool get _editing => widget.routineId != null;

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
    if (_editing) _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _name.dispose();
    _nameFocus.dispose();
    _scroll.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final r = await ref
          .read(routinesRepositoryProvider)
          .get(widget.routineId!);
      _name.text = r.name;
      _notes.text = r.notes ?? '';
      _days.addAll(r.daysOfWeek);
      // Los ejercicios quedan agrupados por grupo muscular.
      _items = groupedByMuscle([
        for (final i in r.items)
          if (i.exercise != null) DraftItem(i.exercise!, i.override),
      ], (d) => d.exercise.group);
      final byId = {for (final i in r.items) i.exerciseId: i.prescription};
      _plan = RoutinePlan(
        exercises: [for (final d in _items) byId[d.exercise.id]!],
        warmupMin: r.warmupMin,
        estimatedTotalMin: r.estimatedTotalMin,
        availableMin: r.availableMin,
        fitsTime: r.fitsTime,
        adjustments: r.adjustments,
      );
      // Si algún ejercicio salió del catálogo, se recalcula sin él.
      if (_items.length != r.items.length) _schedulePreview();
    } catch (e) {
      _error = ApiException.from(e).message;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Cambia la lista (siempre agrupada por grupo muscular) y recalcula.
  void _setItems(List<DraftItem> items) {
    setState(() => _items = groupedByMuscle(items, (d) => d.exercise.group));
    _schedulePreview();
  }

  void _schedulePreview() {
    _debounce?.cancel();
    if (_items.isEmpty) {
      setState(() {
        _plan = null;
        _planError = null;
      });
      return;
    }
    setState(() => _calculating = true);
    _debounce = Timer(const Duration(milliseconds: 350), _preview);
  }

  Future<void> _preview() async {
    final request = ++_planRequest;
    final items = List.of(_items);
    try {
      final plan = await ref.read(routinesRepositoryProvider).preview(items);
      if (!mounted || request != _planRequest) return; // llegó una más nueva
      setState(() {
        _plan = plan;
        _planError = null;
        _calculating = false;
      });
    } catch (e) {
      if (!mounted || request != _planRequest) return;
      setState(() {
        _planError = ApiException.from(e).message;
        _calculating = false;
      });
    }
  }

  Future<void> _addExercises() async {
    final picked = await Navigator.of(context).push<List<ExerciseSummary>>(
      MaterialPageRoute(
        builder: (_) => ClientBackdrop(
          child: ExercisePickerPage(
            alreadyAdded: {for (final i in _items) i.exercise.id},
            maxToAdd: 20 - _items.length,
          ),
        ),
      ),
    );
    if (picked == null || picked.isEmpty) return;
    _setItems([..._items, for (final e in picked) DraftItem(e)]);
  }

  Future<void> _adjust(int index) async {
    final item = _items[index];
    final calculated = _planFor(index);
    if (calculated == null) return;
    final result = await showModalBottomSheet<RoutineOverride>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _AdjustSheet(
        exercise: item.exercise,
        calculated: calculated,
        current: item.override,
      ),
    );
    if (result == null) return;
    final items = List.of(_items);
    items[index] = DraftItem(item.exercise, result);
    _setItems(items);
  }

  /// Prescripción vigente del ejercicio en la posición [index], si ya se calculó.
  ItemPrescription? _planFor(int index) {
    final p = _plan;
    if (p == null || index >= p.exercises.length) return null;
    return p.exercises[index];
  }

  Future<void> _save() async {
    if (_saving) return;
    // Falta el nombre: se dice en el campo y se lleva al usuario hasta él.
    if (_name.text.trim().isEmpty) {
      setState(() => _nameError = 'El nombre es obligatorio');
      if (_scroll.hasClients) {
        await _scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
      _nameFocus.requestFocus();
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = ref.read(routinesRepositoryProvider);
    final days = _days.toList()..sort();
    try {
      if (_editing) {
        await repo.update(
          widget.routineId!,
          name: _name.text.trim(),
          daysOfWeek: days,
          notes: _notes.text.trim(),
          items: _items,
        );
        ref.invalidate(myRoutinesProvider);
        if (mounted) context.pop(true);
      } else {
        final created = await repo.create(
          name: _name.text.trim(),
          daysOfWeek: days,
          notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
          items: _items,
        );
        ref.invalidate(myRoutinesProvider);
        if (mounted) context.pushReplacement(Routes.routine(created.id));
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = ApiException.from(e).message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // El nombre no bloquea el botón: si falta, al tocarlo se avisa.
    final canSave =
        _items.isNotEmpty && !_saving && !_calculating && _planError == null;

    return Scaffold(
      appBar: AppBar(title: Text(_editing ? 'Editar rutina' : 'Nueva rutina')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: ReorderableListView.builder(
                scrollController: _scroll,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                buildDefaultDragHandles: false,
                header: _header(theme),
                footer: _footer(theme),
                itemCount: _items.length,
                onReorder: (from, to) {
                  final items = List.of(_items);
                  final moved = items.removeAt(from);
                  items.insert(to > from ? to - 1 : to, moved);
                  _setItems(items);
                },
                itemBuilder: (context, i) => _ItemTile(
                  key: ValueKey(_items[i].exercise.id),
                  index: i,
                  // El primero de cada grupo muscular lleva el encabezado.
                  sectionCount:
                      i == 0 ||
                          _items[i - 1].exercise.group !=
                              _items[i].exercise.group
                      ? _items
                            .where(
                              (d) =>
                                  d.exercise.group == _items[i].exercise.group,
                            )
                            .length
                      : null,
                  item: _items[i],
                  plan: _calculating ? null : _planFor(i),
                  onAdjust: () => _adjust(i),
                  onRemove: () => _setItems(List.of(_items)..removeAt(i)),
                ),
              ),
            ),
      bottomNavigationBar: _loading
          ? null
          : ColoredBox(
              color: const Color(0xF20B0C0E),
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_error != null) ...[
                        ErrorBanner(_error!),
                        const SizedBox(height: 8),
                      ],
                      _summary(theme),
                      const SizedBox(height: 10),
                      FilledButton(
                        onPressed: canSave ? _save : null,
                        child: _saving
                            ? const SizedBox.square(
                                dimension: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                ),
                              )
                            : Text(
                                _editing ? 'Guardar cambios' : 'Guardar rutina',
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Widget _header(ThemeData theme) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        key: const Key('routine.name'),
        controller: _name,
        focusNode: _nameFocus,
        // Al escribir el nombre desaparece el aviso de obligatorio.
        onChanged: (v) {
          if (_nameError != null && v.trim().isNotEmpty) {
            setState(() => _nameError = null);
          }
        },
        maxLength: 60,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          // Campo obligatorio: asterisco rojo en la etiqueta y aviso debajo.
          label: const Text.rich(
            TextSpan(
              text: 'Nombre de la rutina',
              children: [
                TextSpan(
                  text: ' *',
                  style: TextStyle(color: AppColors.red),
                ),
              ],
            ),
          ),
          hintText: 'Ej.: Torso, Pierna, Full body',
          helperText: 'Obligatorio',
          errorText: _nameError,
        ),
      ),
      const SizedBox(height: 4),
      Text('Días', style: theme.textTheme.titleSmall),
      const SizedBox(height: 8),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (var d = 1; d <= 7; d++)
            FilterChip(
              key: Key('routine.day.$d'),
              label: Text(weekdayNames[d - 1].substring(0, 3)),
              selected: _days.contains(d),
              onSelected: (on) =>
                  setState(() => on ? _days.add(d) : _days.remove(d)),
            ),
        ],
      ),
      const SizedBox(height: 20),
      Text('Ejercicios (${_items.length})', style: theme.textTheme.titleMedium),
      if (_items.length > 1)
        Text(
          'Mantén presionada la imagen para cambiar el orden',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      const SizedBox(height: 8),
    ],
  );

  Widget _footer(ThemeData theme) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_items.length < 20)
        OutlinedButton.icon(
          key: const Key('routine.add'),
          style: OutlinedButton.styleFrom(minimumSize: const Size(64, 52)),
          onPressed: _addExercises,
          icon: const Icon(Icons.add),
          label: Text(
            _items.isEmpty ? 'Agregar ejercicios' : 'Agregar más ejercicios',
          ),
        ),
      const SizedBox(height: 20),
      TextField(
        controller: _notes,
        maxLength: 300,
        minLines: 1,
        maxLines: 4,
        decoration: const InputDecoration(
          labelText: 'Notas (opcional)',
          hintText: 'Ej.: calentar hombros antes del press',
        ),
      ),
    ],
  );

  Widget _summary(ThemeData theme) {
    if (_items.isEmpty) {
      return Text(
        'Agrega ejercicios para calcular tu rutina.',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }
    if (_planError != null) {
      return Row(
        children: [
          const Icon(Icons.error_outline, color: AppColors.warning),
          const SizedBox(width: 8),
          Expanded(child: Text(_planError!)),
          TextButton(
            onPressed: _schedulePreview,
            child: const Text('Reintentar'),
          ),
        ],
      );
    }
    final plan = _plan;
    if (plan == null || _calculating) {
      return const Row(
        children: [
          SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          SizedBox(width: 10),
          Text('Calculando…'),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TimeBudgetBar(
          estimatedMin: plan.estimatedTotalMin,
          availableMin: plan.availableMin,
        ),
        for (final a in plan.adjustments)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              a,
              style: theme.textTheme.bodySmall?.copyWith(
                color: plan.fitsTime ? AppColors.grey : AppColors.warning,
              ),
            ),
          ),
      ],
    );
  }
}

class _ItemTile extends StatelessWidget {
  const _ItemTile({
    super.key,
    required this.index,
    required this.item,
    required this.plan,
    required this.onAdjust,
    required this.onRemove,
    this.sectionCount,
  });

  /// Si no es null, este ejercicio abre su grupo muscular (cuántos tiene).
  final int? sectionCount;
  final int index;
  final DraftItem item;
  final ItemPrescription? plan;
  final VoidCallback onAdjust;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final e = item.exercise;
    final p = plan;
    final card = Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: p == null ? null : onAdjust,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 4, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ReorderableDelayedDragStartListener(
                  index: index,
                  child: ExerciseThumb(url: e.thumbnailUrl, group: e.group),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${index + 1}. ${e.name}',
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 4),
                      if (p == null)
                        Text('…', style: theme.textTheme.bodyMedium)
                      else ...[
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              p.volumeText,
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: AppColors.red,
                              ),
                            ),
                            Text(
                              p.restText,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            if (p.customized) const TagChip('Ajustado'),
                          ],
                        ),
                        WarningLines(p.warnings),
                      ],
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Opciones',
                  onSelected: (v) => v == 'adjust' ? onAdjust() : onRemove(),
                  itemBuilder: (_) => [
                    if (p != null)
                      const PopupMenuItem(
                        value: 'adjust',
                        child: Text('Ajustar series y descanso'),
                      ),
                    const PopupMenuItem(value: 'remove', child: Text('Quitar')),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final count = sectionCount;
    if (count == null) return card;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MuscleSectionHeader(group: e.group, count: count),
        card,
      ],
    );
  }
}

/// Ajuste manual de un ejercicio. Devuelve el ajuste (vacío = usar lo calculado).
class _AdjustSheet extends StatefulWidget {
  const _AdjustSheet({
    required this.exercise,
    required this.calculated,
    required this.current,
  });

  final ExerciseSummary exercise;
  final ItemPrescription calculated;
  final RoutineOverride current;

  @override
  State<_AdjustSheet> createState() => _AdjustSheetState();
}

class _AdjustSheetState extends State<_AdjustSheet> {
  late int _sets = widget.calculated.sets;
  late int? _repsMin = widget.calculated.repsMin;
  late int? _repsMax = widget.calculated.repsMax;
  late int? _duration = widget.calculated.durationSec;
  late int _rest = widget.calculated.restSec;

  /// Cardio: una sola serie y sin descanso; solo cambia la duración.
  bool get _cardio => widget.exercise.group == MuscleGroup.cardio;

  RoutineOverride get _result => RoutineOverride(
    sets: _cardio ? null : _sets,
    repsMin: _repsMin,
    repsMax: _repsMax,
    durationSec: _duration,
    restSec: _cardio ? null : _rest,
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = widget.calculated;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.exercise.name, style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              'Calculado para ti: ${c.volumeText} · ${c.restText.toLowerCase()}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            if (!_cardio)
              _Stepper(
                label: 'Series',
                value: _sets,
                min: 1,
                max: 10,
                onChanged: (v) => setState(() => _sets = v),
              ),
            if (_repsMin != null && _repsMax != null) ...[
              _Stepper(
                label: 'Repeticiones mínimas',
                value: _repsMin!,
                min: 1,
                max: 50,
                onChanged: (v) => setState(() {
                  _repsMin = v;
                  if (_repsMax! < v) _repsMax = v;
                }),
              ),
              _Stepper(
                label: 'Repeticiones máximas',
                value: _repsMax!,
                min: 1,
                max: 50,
                onChanged: (v) => setState(() {
                  _repsMax = v;
                  if (_repsMin! > v) _repsMin = v;
                }),
              ),
            ],
            if (_duration != null)
              _Stepper(
                label: _cardio ? 'Duración (min)' : 'Duración por serie (s)',
                value: _cardio ? _duration! ~/ 60 : _duration!,
                min: _cardio ? 1 : 5,
                max: _cardio ? 120 : 600,
                step: _cardio ? 1 : 5,
                onChanged: (v) =>
                    setState(() => _duration = _cardio ? v * 60 : v),
              ),
            if (!_cardio)
              _Stepper(
                label: 'Descanso (s)',
                value: _rest,
                min: 0,
                max: 600,
                step: 15,
                onChanged: (v) => setState(() => _rest = v),
              ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(64, 52),
                    ),
                    onPressed: () =>
                        Navigator.pop(context, const RoutineOverride()),
                    child: const Text('Usar lo calculado'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.pop(context, _result),
                    child: const Text('Aplicar'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.step = 1,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final int step;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: theme.textTheme.bodyLarge)),
          IconButton.outlined(
            tooltip: 'Menos',
            onPressed: value - step >= min
                ? () => onChanged(value - step)
                : null,
            icon: const Icon(Icons.remove),
          ),
          SizedBox(
            width: 56,
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge,
            ),
          ),
          IconButton.outlined(
            tooltip: 'Más',
            onPressed: value + step <= max
                ? () => onChanged(value + step)
                : null,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
    );
  }
}

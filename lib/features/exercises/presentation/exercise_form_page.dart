import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/auth_layout.dart';
import '../data/exercises_repository.dart';
import '../domain/exercise_models.dart';

/// Administrador: crear o editar un ejercicio del catálogo.
/// Devuelve el ejercicio guardado al cerrar.
class ExerciseFormPage extends ConsumerStatefulWidget {
  const ExerciseFormPage({super.key, this.exercise, this.initialGroup});

  final ExerciseDetail? exercise;
  final MuscleGroup? initialGroup;

  @override
  ConsumerState<ExerciseFormPage> createState() => _ExerciseFormPageState();
}

class _ExerciseFormPageState extends ConsumerState<ExerciseFormPage> {
  final _formKey = GlobalKey<FormState>();
  late final ExerciseDetail? _e = widget.exercise;

  late final _name = TextEditingController(text: _e?.name);
  late final _description = TextEditingController(text: _e?.description);
  late final _steps = TextEditingController(text: _e?.instructions.join('\n'));
  late final _mistakes = TextEditingController(
    text: _e?.commonMistakes.join('\n'),
  );
  late final _tips = TextEditingController(text: _e?.tips.join('\n'));

  late MuscleGroup _group =
      _e?.group ?? widget.initialGroup ?? MuscleGroup.chest;
  late Difficulty _difficulty = _e?.difficulty ?? Difficulty.beginner;
  late bool _byTime = _e?.byTime ?? false;
  late ExerciseKind _kind = _e?.kind ?? ExerciseKind.compound;
  late final Set<Equipment> _equipment = {...?_e?.equipment};
  late final Set<String> _primary = {...?_e?.primaryMuscles.map((m) => m.id)};
  late final Set<String> _secondary = {
    ...?_e?.secondaryMuscles.map((m) => m.id),
  };
  late final Set<String> _injuries = {...?_e?.contraindicationCodes};
  late bool _active = _e?.active ?? true;

  late final Future<List<Muscle>> _muscles = ref
      .read(exercisesRepositoryProvider)
      .muscles();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _description, _steps, _mistakes, _tips]) {
      c.dispose();
    }
    super.dispose();
  }

  List<String> _lines(TextEditingController c) => c.text
      .split('\n')
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .toList();

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    if (_primary.isEmpty) {
      setState(() => _error = 'Elige al menos un músculo principal');
      return;
    }
    final fields = {
      'name': _name.text.trim(),
      'muscleGroup': _group.code,
      'description': _description.text.trim(),
      'primaryMuscles': _primary.toList(),
      'secondaryMuscles': _secondary.difference(_primary).toList(),
      'equipment': _equipment.map((e) => e.code).toList(),
      'difficulty': _difficulty.code,
      'mode': _byTime ? 'TIME' : 'REPS',
      'category': _kind.code,
      'instructions': _lines(_steps),
      'commonMistakes': _lines(_mistakes),
      'tips': _lines(_tips),
      'contraindications': _injuries.toList(),
      'active': _active,
    };
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repo = ref.read(exercisesRepositoryProvider);
      final saved = _e == null
          ? await repo.create(fields)
          : await repo.update(_e.id, fields);
      if (mounted) Navigator.of(context).pop(saved);
    } catch (e) {
      if (mounted) setState(() => _error = ApiException.from(e).message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const gap = SizedBox(height: 16);
    Widget title(String text) => Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Text(text, style: theme.textTheme.titleMedium),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(_e == null ? 'Nuevo ejercicio' : 'Editar ejercicio'),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Nombre'),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Ingresa el nombre'
                    : null,
              ),
              gap,
              DropdownButtonFormField<MuscleGroup>(
                initialValue: _group,
                decoration: const InputDecoration(labelText: 'Categoría'),
                items: [
                  for (final g in MuscleGroup.values)
                    DropdownMenuItem(value: g, child: Text(g.label)),
                ],
                onChanged: (g) => setState(() => _group = g ?? _group),
              ),
              gap,
              TextFormField(
                controller: _description,
                maxLines: 2,
                maxLength: 300,
                decoration: const InputDecoration(
                  labelText: 'Descripción corta (opcional)',
                ),
              ),
              title('Nivel y tipo'),
              SegmentedButton<Difficulty>(
                // Sin el ícono de check, "Principiante" cabe en un renglón.
                showSelectedIcon: false,
                segments: [
                  for (final d in Difficulty.values)
                    ButtonSegment(value: d, label: Text(d.label)),
                ],
                selected: {_difficulty},
                onSelectionChanged: (s) =>
                    setState(() => _difficulty = s.first),
              ),
              const SizedBox(height: 12),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                    value: false,
                    icon: Icon(Icons.repeat),
                    label: Text('Repeticiones'),
                  ),
                  ButtonSegment(
                    value: true,
                    icon: Icon(Icons.timer_outlined),
                    label: Text('Por tiempo'),
                  ),
                ],
                selected: {_byTime},
                onSelectionChanged: (s) => setState(() => _byTime = s.first),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  for (final k in ExerciseKind.values)
                    ChoiceChip(
                      label: Text(k.label),
                      selected: _kind == k,
                      onSelected: (_) => setState(() => _kind = k),
                    ),
                ],
              ),
              title('Equipo'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final eq in Equipment.values)
                    FilterChip(
                      label: Text(eq.label),
                      selected: _equipment.contains(eq),
                      onSelected: (on) => setState(
                        () => on ? _equipment.add(eq) : _equipment.remove(eq),
                      ),
                    ),
                ],
              ),
              FutureBuilder<List<Muscle>>(
                future: _muscles,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Padding(
                      padding: const EdgeInsets.only(top: 24),
                      child: Text(ApiException.from(snapshot.error!).message),
                    );
                  }
                  final muscles = snapshot.data;
                  if (muscles == null) {
                    return const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      title('Músculos principales'),
                      _MusclePicker(
                        muscles: muscles,
                        selected: _primary,
                        color: AppColors.red,
                        onToggle: (id) => setState(() {
                          _primary.contains(id)
                              ? _primary.remove(id)
                              : _primary.add(id);
                          _secondary.remove(id);
                        }),
                      ),
                      title('Músculos secundarios'),
                      _MusclePicker(
                        muscles: muscles
                            .where((m) => !_primary.contains(m.id))
                            .toList(),
                        selected: _secondary,
                        color: AppColors.warning,
                        onToggle: (id) => setState(
                          () => _secondary.contains(id)
                              ? _secondary.remove(id)
                              : _secondary.add(id),
                        ),
                      ),
                    ],
                  );
                },
              ),
              title('Contenido'),
              TextFormField(
                controller: _steps,
                minLines: 3,
                maxLines: 8,
                decoration: const InputDecoration(
                  labelText: 'Cómo hacerlo',
                  helperText: 'Un paso por renglón, en orden',
                  alignLabelWithHint: true,
                ),
                validator: (v) =>
                    _lines(_steps).isEmpty ? 'Escribe al menos un paso' : null,
              ),
              gap,
              TextFormField(
                controller: _mistakes,
                minLines: 2,
                maxLines: 6,
                decoration: const InputDecoration(
                  labelText: 'Errores comunes',
                  helperText: 'Uno por renglón',
                  alignLabelWithHint: true,
                ),
              ),
              gap,
              TextFormField(
                controller: _tips,
                minLines: 1,
                maxLines: 6,
                decoration: const InputDecoration(
                  labelText: 'Consejos (opcional)',
                  helperText: 'Uno por renglón',
                  alignLabelWithHint: true,
                ),
              ),
              title('No recomendado con lesión de'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final entry in injuryLabels.entries)
                    FilterChip(
                      label: Text(entry.value),
                      selected: _injuries.contains(entry.key),
                      onSelected: (on) => setState(
                        () => on
                            ? _injuries.add(entry.key)
                            : _injuries.remove(entry.key),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Visible en el catálogo'),
                subtitle: const Text(
                  'Si lo desactivas, los clientes dejan de verlo',
                ),
                value: _active,
                onChanged: (v) => setState(() => _active = v),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[
                ErrorBanner(_error!),
                const SizedBox(height: 8),
              ],
              FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      )
                    : const Text('Guardar'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Chips de músculos agrupados por categoría.
class _MusclePicker extends StatelessWidget {
  const _MusclePicker({
    required this.muscles,
    required this.selected,
    required this.color,
    required this.onToggle,
  });

  final List<Muscle> muscles;
  final Set<String> selected;
  final Color color;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final m in muscles)
          FilterChip(
            label: Text(m.name),
            selected: selected.contains(m.id),
            selectedColor: color.withValues(alpha: 0.3),
            checkmarkColor: color,
            onSelected: (_) => onToggle(m.id),
          ),
      ],
    );
  }
}

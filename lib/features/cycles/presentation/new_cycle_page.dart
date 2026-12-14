import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/router/app_router.dart';
import '../../routines/data/routines_repository.dart';
import '../../routines/domain/routine_models.dart';
import '../data/cycles_repository.dart';

const _monthNames = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];

/// Iniciar un ciclo: nombre, rutinas que se seguirán y duración.
class NewCyclePage extends ConsumerStatefulWidget {
  const NewCyclePage({super.key});

  static const weekOptions = [4, 6, 8, 12];

  @override
  ConsumerState<NewCyclePage> createState() => _NewCyclePageState();
}

class _NewCyclePageState extends ConsumerState<NewCyclePage> {
  late final _name = TextEditingController(
    text: 'Ciclo de ${_monthNames[DateTime.now().month - 1]}',
  );
  Set<String>? _selected;
  int _weeks = 8;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty || (_selected?.isEmpty ?? true)) return;
    setState(() => _saving = true);
    try {
      final c = await ref
          .read(cyclesRepositoryProvider)
          .create(name: name, routineIds: _selected!.toList(), weeks: _weeks);
      ref.invalidate(myCyclesProvider);
      if (!mounted) return;
      context.pushReplacement(Routes.cycle(c.summary.id));
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(ApiException.from(e).message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final routines = ref.watch(myRoutinesProvider);
    final list = routines.value ?? const <RoutineSummary>[];
    // Por defecto, las rutinas que tienen días asignados.
    _selected ??= routines.hasValue
        ? {
            for (final r in list)
              if (r.daysOfWeek.isNotEmpty) r.id,
          }
        : null;
    final selected = _selected ?? const <String>{};
    final canSave =
        !_saving && selected.isNotEmpty && _name.text.trim().isNotEmpty;

    return Scaffold(
      appBar: AppBar(title: const Text('Iniciar ciclo')),
      bottomNavigationBar: ColoredBox(
        color: const Color(0xF20B0C0E),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: FilledButton(
              key: const Key('cycle.save'),
              onPressed: canSave ? _save : null,
              child: Text(_saving ? 'Guardando…' : 'Iniciar hoy'),
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                TextField(
                  key: const Key('cycle.name'),
                  controller: _name,
                  maxLength: 60,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Nombre del ciclo',
                  ),
                ),
                const SizedBox(height: 8),
                Text('Duración', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                SegmentedButton<int>(
                  segments: [
                    for (final w in NewCyclePage.weekOptions)
                      ButtonSegment(value: w, label: Text('$w sem')),
                  ],
                  selected: {_weeks},
                  showSelectedIcon: false,
                  onSelectionChanged: (s) => setState(() => _weeks = s.first),
                ),
                const SizedBox(height: 6),
                Text(
                  'Se recomiendan 6 a 8 semanas: es el tiempo en que los '
                  'cambios de fuerza y de medidas se distinguen del margen '
                  'de error.',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 20),
                Text('Rutinas del ciclo', style: theme.textTheme.titleMedium),
                const SizedBox(height: 4),
                ...routines.when(
                  loading: () => const [
                    Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  ],
                  error: (e, _) => [Text(ApiException.from(e).message)],
                  data: (items) => items.isEmpty
                      ? [
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              'Primero crea una rutina en "Mis rutinas" o usa '
                              'una de las rutinas recomendadas.',
                            ),
                          ),
                        ]
                      : [
                          for (final r in items)
                            CheckboxListTile(
                              key: Key('cycle.routine.${r.id}'),
                              contentPadding: EdgeInsets.zero,
                              value: selected.contains(r.id),
                              onChanged: (v) => setState(() {
                                _selected = {...selected};
                                v == true
                                    ? _selected!.add(r.id)
                                    : _selected!.remove(r.id);
                              }),
                              title: Text(r.name),
                              subtitle: Text(
                                '${daysText(r.daysOfWeek)} · '
                                '${r.exerciseCount} ejercicios',
                              ),
                            ),
                        ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

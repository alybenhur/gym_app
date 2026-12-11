import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../exercises/data/exercises_repository.dart';
import '../../exercises/domain/exercise_models.dart';
import 'routine_widgets.dart';

/// Elegir varios ejercicios del catálogo. Devuelve los elegidos, en el orden
/// en que se marcaron.
class ExercisePickerPage extends ConsumerStatefulWidget {
  const ExercisePickerPage({
    super.key,
    this.alreadyAdded = const {},
    this.maxToAdd = 20,
  });

  final Set<String> alreadyAdded;
  final int maxToAdd;

  @override
  ConsumerState<ExercisePickerPage> createState() => _ExercisePickerPageState();
}

class _ExercisePickerPageState extends ConsumerState<ExercisePickerPage> {
  final _search = TextEditingController();
  MuscleGroup? _group;
  String _query = '';
  Timer? _debounce;
  late Future<List<ExerciseSummary>> _results = _load();
  final List<ExerciseSummary> _picked = [];

  Future<List<ExerciseSummary>> _load() =>
      ref.read(exercisesRepositoryProvider).list(group: _group, query: _query);

  // Con llaves: la forma corta `() => _results = _load()` devuelve un Future
  // y Flutter cancela el setState (la lista y la categoría no se actualizaban).
  void _reload() => setState(() {
    _results = _load();
  });

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _toggle(ExerciseSummary e) {
    setState(() {
      final i = _picked.indexWhere((p) => p.id == e.id);
      if (i >= 0) {
        _picked.removeAt(i);
      } else if (_picked.length < widget.maxToAdd) {
        _picked.add(e);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Una rutina tiene máximo 20 ejercicios'),
          ),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Agregar ejercicios')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: TextField(
                controller: _search,
                textInputAction: TextInputAction.search,
                decoration: const InputDecoration(
                  hintText: 'Buscar ejercicio',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (v) {
                  _debounce?.cancel();
                  _debounce = Timer(const Duration(milliseconds: 300), () {
                    _query = v.trim();
                    _reload();
                  });
                },
              ),
            ),
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  for (final g in [null, ...MuscleGroup.values])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(g?.label ?? 'Todos'),
                        selected: _group == g,
                        onSelected: (_) {
                          _group = g;
                          _reload();
                        },
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Expanded(
              child: FutureBuilder<List<ExerciseSummary>>(
                future: _results,
                builder: (context, snap) {
                  if (snap.hasError) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              ApiException.from(snap.error!).message,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton(
                              onPressed: _reload,
                              child: const Text('Reintentar'),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  final list = snap.data;
                  if (list == null) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (list.isEmpty) {
                    return const Center(child: Text('No hay ejercicios'));
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
                    itemCount: list.length,
                    itemBuilder: (context, i) {
                      final e = list[i];
                      final added = widget.alreadyAdded.contains(e.id);
                      final picked = _picked.any((p) => p.id == e.id);
                      return ListTile(
                        enabled: !added,
                        onTap: added ? null : () => _toggle(e),
                        leading: ExerciseThumb(
                          url: e.thumbnailUrl,
                          group: e.group,
                          size: 48,
                        ),
                        title: Text(e.name),
                        subtitle: Text(
                          added
                              ? 'Ya está en la rutina'
                              : [
                                  e.group?.label,
                                  e.difficulty.label,
                                ].whereType<String>().join(' · '),
                        ),
                        trailing: Checkbox(
                          value: added || picked,
                          onChanged: added ? null : (_) => _toggle(e),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: ColoredBox(
        color: const Color(0xF20B0C0E),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: FilledButton.icon(
              onPressed: _picked.isEmpty
                  ? null
                  : () => Navigator.of(context).pop(_picked),
              icon: const Icon(Icons.check),
              label: Text(
                _picked.isEmpty
                    ? 'Elige ejercicios'
                    : 'Agregar ${_picked.length} '
                          '${_picked.length == 1 ? 'ejercicio' : 'ejercicios'}',
              ),
            ),
          ),
        ),
      ),
    );
  }
}

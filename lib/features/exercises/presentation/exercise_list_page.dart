import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/domain/app_user.dart';
import '../data/exercises_repository.dart';
import '../domain/exercise_models.dart';
import 'exercise_form_page.dart';
import 'exercise_tile.dart';

/// Ejercicios de una categoría, con búsqueda y filtros de equipo y dificultad.
class ExerciseListPage extends ConsumerStatefulWidget {
  const ExerciseListPage({super.key, required this.group});

  final MuscleGroup group;

  @override
  ConsumerState<ExerciseListPage> createState() => _ExerciseListPageState();
}

class _ExerciseListPageState extends ConsumerState<ExerciseListPage> {
  bool get _isAdmin =>
      ref.read(authControllerProvider).value?.role == UserRole.admin;

  Future<void> _create() async {
    final saved = await Navigator.of(context).push<ExerciseDetail>(
      MaterialPageRoute(
        builder: (_) => ExerciseFormPage(initialGroup: widget.group),
      ),
    );
    if (saved != null && mounted) await _load();
  }

  final _search = TextEditingController();
  Timer? _debounce;
  Equipment? _equipment;
  Difficulty? _difficulty;
  List<ExerciseSummary>? _items;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final query = _search.text;
    final equipment = _equipment;
    final difficulty = _difficulty;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await ref
          .read(exercisesRepositoryProvider)
          .list(
            group: widget.group,
            query: query,
            equipment: equipment,
            difficulty: difficulty,
            // El administrador también ve los inactivos para poder reactivarlos.
            includeInactive: _isAdmin,
          );
      final current =
          query == _search.text &&
          equipment == _equipment &&
          difficulty == _difficulty;
      if (mounted && current) setState(() => _items = rows);
    } catch (e) {
      if (mounted) setState(() => _error = ApiException.from(e).message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _load);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final items = _items;
    return Scaffold(
      appBar: AppBar(title: Text(widget.group.label)),
      floatingActionButton: _isAdmin
          ? FloatingActionButton.extended(
              onPressed: _create,
              icon: const Icon(Icons.add),
              label: const Text('Nuevo ejercicio'),
            )
          : null,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: TextField(
                controller: _search,
                onChanged: _onSearch,
                textInputAction: TextInputAction.search,
                decoration: const InputDecoration(
                  labelText: 'Buscar',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
            ),
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  PopupMenuButton<Equipment?>(
                    tooltip: 'Filtrar por equipo',
                    onSelected: (value) {
                      setState(() => _equipment = value);
                      _load();
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(
                        value: null,
                        child: Text('Todo el equipo'),
                      ),
                      for (final e in Equipment.values)
                        PopupMenuItem(value: e, child: Text(e.label)),
                    ],
                    child: Chip(
                      avatar: const Icon(Icons.tune, size: 18),
                      label: Text(_equipment?.label ?? 'Equipo'),
                      side: BorderSide(
                        color: _equipment == null
                            ? theme.colorScheme.outline
                            : theme.colorScheme.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  for (final d in Difficulty.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: Text(d.label),
                        selected: _difficulty == d,
                        onSelected: (on) {
                          setState(() => _difficulty = on ? d : null);
                          _load();
                        },
                      ),
                    ),
                ],
              ),
            ),
            _loading
                ? const LinearProgressIndicator(minHeight: 2)
                : const SizedBox(height: 2),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  _error!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            Expanded(
              child: items == null
                  ? const SizedBox()
                  : items.isEmpty
                  ? Center(
                      child: Text(
                        'No hay ejercicios con estos filtros',
                        style: TextStyle(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        itemCount: items.length,
                        separatorBuilder: (_, _) =>
                            const Divider(height: 1, indent: 84),
                        itemBuilder: (_, i) => ExerciseTile(items[i]),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

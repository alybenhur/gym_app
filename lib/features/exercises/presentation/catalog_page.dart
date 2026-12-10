import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/domain/app_user.dart';
import '../data/exercises_repository.dart';
import '../domain/exercise_models.dart';
import 'exercise_form_page.dart';
import 'exercise_tile.dart';

/// Catálogo: cuadrícula de categorías por grupo muscular y búsqueda general.
class CatalogPage extends ConsumerStatefulWidget {
  const CatalogPage({super.key});

  @override
  ConsumerState<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends ConsumerState<CatalogPage> {
  late Future<List<GroupCount>> _groups = ref
      .read(exercisesRepositoryProvider)
      .groups();
  final _search = TextEditingController();
  Timer? _debounce;
  List<ExerciseSummary>? _results;
  String? _error;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String value) {
    _debounce?.cancel();
    if (value.trim().isEmpty) {
      setState(() => _results = null);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final rows = await ref
            .read(exercisesRepositoryProvider)
            .list(query: value);
        if (mounted && _search.text == value) {
          setState(() {
            _results = rows;
            _error = null;
          });
        }
      } catch (e) {
        if (mounted) setState(() => _error = ApiException.from(e).message);
      }
    });
  }

  Future<void> _create() async {
    final saved = await Navigator.of(context).push<ExerciseDetail>(
      MaterialPageRoute(builder: (_) => const ExerciseFormPage()),
    );
    if (saved != null && mounted) {
      _reload();
      await context.push('${Routes.exercises}/${saved.id}');
    }
  }

  void _reload() {
    setState(() {
      _groups = ref.read(exercisesRepositoryProvider).groups();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final results = _results;
    return Scaffold(
      appBar: AppBar(title: const Text('Ejercicios')),
      floatingActionButton:
          ref.watch(authControllerProvider).value?.role == UserRole.admin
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
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: TextField(
                controller: _search,
                onChanged: _onSearch,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  labelText: 'Buscar ejercicio',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Borrar',
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            _search.clear();
                            _onSearch('');
                          },
                        ),
                ),
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  _error!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            Expanded(
              child: results != null
                  ? results.isEmpty
                        ? Center(
                            child: Text(
                              'No encontramos ejercicios con ese nombre',
                              style: TextStyle(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          )
                        : ListView(
                            children: [
                              for (final e in results) ExerciseTile(e),
                            ],
                          )
                  : FutureBuilder<List<GroupCount>>(
                      future: _groups,
                      builder: (context, snapshot) {
                        if (snapshot.hasError) {
                          return Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  ApiException.from(snapshot.error!).message,
                                ),
                                const SizedBox(height: 12),
                                FilledButton.tonal(
                                  onPressed: _reload,
                                  child: const Text('Reintentar'),
                                ),
                              ],
                            ),
                          );
                        }
                        if (!snapshot.hasData) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        return _GroupGrid(snapshot.data!);
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GroupGrid extends StatelessWidget {
  const _GroupGrid(this.groups);
  final List<GroupCount> groups;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final width = MediaQuery.sizeOf(context).width;
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: width > 900 ? 4 : (width > 600 ? 3 : 2),
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        mainAxisExtent: 120,
      ),
      itemCount: groups.length,
      itemBuilder: (context, i) {
        final g = groups[i];
        return Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () =>
                context.push('${Routes.exercises}/group/${g.group.code}'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(g.group.icon, size: 30, color: AppColors.red),
                  const Spacer(),
                  Text(
                    g.group.label,
                    style: theme.textTheme.titleSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    g.count == 1 ? '1 ejercicio' : '${g.count} ejercicios',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

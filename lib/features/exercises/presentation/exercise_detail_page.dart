import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/domain/app_user.dart';
import '../data/exercises_repository.dart';
import '../domain/exercise_models.dart';
import 'exercise_animation.dart';
import 'exercise_form_page.dart';

/// Detalle: animación, músculos que trabaja, cómo hacerlo y errores comunes.
class ExerciseDetailPage extends ConsumerStatefulWidget {
  const ExerciseDetailPage({super.key, required this.exerciseId});

  final String exerciseId;

  @override
  ConsumerState<ExerciseDetailPage> createState() => _ExerciseDetailPageState();
}

class _ExerciseDetailPageState extends ConsumerState<ExerciseDetailPage> {
  late Future<ExerciseDetail> _future = _load();
  bool _busy = false;

  Future<ExerciseDetail> _load() =>
      ref.read(exercisesRepositoryProvider).get(widget.exerciseId);

  void _show(ExerciseDetail updated) {
    setState(() {
      _future = Future.value(updated);
    });
  }

  void _snack(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _edit(ExerciseDetail e) async {
    final saved = await Navigator.of(context).push<ExerciseDetail>(
      MaterialPageRoute(builder: (_) => ExerciseFormPage(exercise: e)),
    );
    if (saved != null && mounted) _show(saved);
  }

  Future<void> _upload(ExerciseDetail e) async {
    final file = await FilePicker.pickFile(type: FileType.video);
    if (file == null || !mounted) return;
    final size = await file.length() ?? 0;
    // En la web no hay ruta de archivo: se envían los bytes.
    final path = kIsWeb ? null : file.path;
    final bytes = path == null ? await file.xFile.readAsBytes() : null;
    if (!mounted) return;
    if (size > 50 * 1024 * 1024) {
      _snack('El video pesa más de 50 MB. Usa una animación más corta.');
      return;
    }

    final progress = ValueNotifier<double>(0);
    setState(() => _busy = true);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Subiendo animación'),
        content: ValueListenableBuilder<double>(
          valueListenable: progress,
          builder: (_, p, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LinearProgressIndicator(value: p > 0 ? p : null),
              const SizedBox(height: 12),
              Text(p > 0 ? '${(p * 100).round()} %' : 'Preparando…'),
            ],
          ),
        ),
      ),
    );
    try {
      final updated = await ref
          .read(exercisesRepositoryProvider)
          .uploadAnimation(
            e.id,
            PickedVideo(name: file.name, path: path, bytes: bytes, size: size),
            onProgress: (p) => progress.value = p,
          );
      if (!mounted) return;
      Navigator.of(context).pop(); // cierra el progreso
      _show(updated);
      _snack('Animación actualizada');
    } catch (error) {
      if (!mounted) return;
      Navigator.of(context).pop();
      _snack(ApiException.from(error).message);
    } finally {
      progress.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _removeAnimation(ExerciseDetail e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Quitar la animación?'),
        content: const Text(
          'El ejercicio queda sin video hasta que subas otro. '
          'El archivo sigue guardado en Cloudinary.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Quitar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      _show(await ref.read(exercisesRepositoryProvider).clearAnimation(e.id));
    } catch (error) {
      if (mounted) _snack(ApiException.from(error).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin =
        ref.watch(authControllerProvider).value?.role == UserRole.admin;
    return FutureBuilder<ExerciseDetail>(
      future: _future,
      builder: (context, snapshot) {
        final e = snapshot.data;
        return Scaffold(
          appBar: AppBar(
            title: Text(e?.name ?? 'Ejercicio'),
            actions: [
              if (isAdmin && e != null)
                IconButton(
                  tooltip: 'Editar ejercicio',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: _busy ? null : () => _edit(e),
                ),
            ],
          ),
          body: SafeArea(
            child: snapshot.hasError
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(ApiException.from(snapshot.error!).message),
                        const SizedBox(height: 12),
                        FilledButton.tonal(
                          onPressed: () => setState(() {
                            _future = _load();
                          }),
                          child: const Text('Reintentar'),
                        ),
                      ],
                    ),
                  )
                : e == null
                ? const Center(child: CircularProgressIndicator())
                : _DetailBody(
                    e,
                    adminPanel: isAdmin
                        ? _AnimationAdmin(
                            exercise: e,
                            busy: _busy,
                            onUpload: () => _upload(e),
                            onRemove: () => _removeAnimation(e),
                          )
                        : null,
                  ),
          ),
        );
      },
    );
  }
}

/// Botones del administrador para la animación, debajo del video.
class _AnimationAdmin extends StatelessWidget {
  const _AnimationAdmin({
    required this.exercise,
    required this.busy,
    required this.onUpload,
    required this.onRemove,
  });

  final ExerciseDetail exercise;
  final bool busy;
  final VoidCallback onUpload;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!exercise.active)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Este ejercicio no está visible para los clientes',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    foregroundColor: AppColors.white,
                  ),
                  onPressed: busy ? null : onUpload,
                  icon: const Icon(Icons.upload_outlined),
                  label: Text(
                    exercise.hasAnimation
                        ? 'Cambiar animación'
                        : 'Subir animación',
                  ),
                ),
              ),
              if (exercise.hasAnimation) ...[
                const SizedBox(width: 8),
                IconButton.outlined(
                  tooltip: 'Quitar animación',
                  onPressed: busy ? null : onRemove,
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _DetailBody extends ConsumerWidget {
  const _DetailBody(this.e, {this.adminPanel});
  final ExerciseDetail e;

  /// Solo para el administrador.
  final Widget? adminPanel;

  Future<void> _showMuscle(BuildContext context, WidgetRef ref, MuscleRef m) {
    final future = ref.read(exercisesRepositoryProvider).muscle(m.slug);
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: FutureBuilder<Muscle>(
            future: future,
            builder: (context, snapshot) {
              final theme = Theme.of(context);
              if (snapshot.hasError) {
                return Text(ApiException.from(snapshot.error!).message);
              }
              final muscle = snapshot.data;
              if (muscle == null) {
                return const SizedBox(
                  height: 120,
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(muscle.name, style: theme.textTheme.headlineSmall),
                  if (muscle.group != null)
                    Text(
                      muscle.group!.label,
                      style: TextStyle(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  if (muscle.description != null) ...[
                    const SizedBox(height: 12),
                    Text(muscle.description!, style: theme.textTheme.bodyLarge),
                  ],
                  if (muscle.functions.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text('Qué hace', style: theme.textTheme.titleSmall),
                    const SizedBox(height: 4),
                    for (final f in muscle.functions)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              '•  ',
                              style: TextStyle(color: AppColors.red),
                            ),
                            Expanded(child: Text(f)),
                          ],
                        ),
                      ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    Widget section(String title) => Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Text(title, style: theme.textTheme.titleMedium),
    );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Animación en bucle desde Cloudinary, o un aviso si aún no la tiene.
        if (e.animationUrl != null)
          ExerciseAnimation(
            url: e.animationUrl!,
            placeholder: e.thumbnailUrl == null
                ? null
                : Image.network(
                    e.thumbnailUrl!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox(),
                  ),
          )
        else
          AspectRatio(
            aspectRatio: 1,
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.black,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: theme.colorScheme.outlineVariant),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    e.group?.icon ?? Icons.fitness_center,
                    size: 64,
                    color: AppColors.grey,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Animación próximamente',
                    style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
        ?adminPanel,
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _InfoChip(Icons.signal_cellular_alt, e.difficulty.label),
            _InfoChip(
              e.byTime ? Icons.timer_outlined : Icons.repeat,
              e.byTime ? 'Por tiempo' : 'Repeticiones',
            ),
            for (final eq in e.equipment)
              _InfoChip(Icons.fitness_center, eq.label),
          ],
        ),
        if (e.description != null && e.description!.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(e.description!, style: theme.textTheme.bodyLarge),
        ],
        section('Músculos que trabaja'),
        Text(
          'Toca un músculo para ver qué hace',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final m in e.primaryMuscles)
              ActionChip(
                avatar: const Icon(
                  Icons.circle,
                  size: 12,
                  color: AppColors.red,
                ),
                label: Text(m.name),
                onPressed: () => _showMuscle(context, ref, m),
              ),
            for (final m in e.secondaryMuscles)
              ActionChip(
                avatar: const Icon(
                  Icons.circle,
                  size: 12,
                  color: AppColors.warning,
                ),
                label: Text(m.name),
                onPressed: () => _showMuscle(context, ref, m),
              ),
          ],
        ),
        if (e.secondaryMuscles.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Rojo: principal · Naranja: secundario',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        if (e.instructions.isNotEmpty) ...[
          section('Cómo hacerlo'),
          for (var i = 0; i < e.instructions.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 13,
                    backgroundColor: AppColors.red,
                    foregroundColor: AppColors.white,
                    child: Text(
                      '${i + 1}',
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      e.instructions[i],
                      style: theme.textTheme.bodyLarge,
                    ),
                  ),
                ],
              ),
            ),
        ],
        if (e.commonMistakes.isNotEmpty) ...[
          section('Errores comunes'),
          for (final m in e.commonMistakes)
            _Bullet(Icons.close_rounded, theme.colorScheme.error, m),
        ],
        if (e.tips.isNotEmpty) ...[
          section('Consejos'),
          for (final t in e.tips)
            _Bullet(Icons.lightbulb_outline, AppColors.success, t),
        ],
        if (e.contraindications.isNotEmpty) ...[
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: theme.colorScheme.errorContainer,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.health_and_safety_outlined,
                  color: theme.colorScheme.onErrorContainer,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Precaución si tienes lesión de: '
                    '${e.contraindications.join(', ').toLowerCase()}. '
                    'Consulta con un entrenador antes de hacerlo.',
                    style: TextStyle(color: theme.colorScheme.onErrorContainer),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 24),
      ],
    );
  }
}

class _InfoChip extends StatelessWidget {
  const _InfoChip(this.icon, this.label);
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Chip(
    avatar: Icon(icon, size: 16, color: AppColors.grey),
    label: Text(label),
    visualDensity: VisualDensity.compact,
  );
}

class _Bullet extends StatelessWidget {
  const _Bullet(this.icon, this.color, this.text);
  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 12),
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.bodyLarge),
        ),
      ],
    ),
  );
}

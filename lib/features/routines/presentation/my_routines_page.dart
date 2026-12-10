import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/application/auth_controller.dart';
import '../../exercises/domain/exercise_models.dart' show injuryLabels;
import '../../profile/domain/physical_profile.dart';

/// Mis rutinas. Las rutinas se calculan con el perfil físico, así que primero
/// se pide completarlo.
class MyRoutinesPage extends ConsumerWidget {
  const MyRoutinesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).value;
    if (user == null) return const Scaffold();
    final profile = user.profile;

    return Scaffold(
      appBar: AppBar(title: const Text('Mis rutinas')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: profile.isComplete
                  ? [
                      _ProfileSummary(profile),
                      const SizedBox(height: 16),
                      const _NoRoutinesYet(),
                    ]
                  : [const _CompleteProfile()],
            ),
          ),
        ),
      ),
    );
  }
}

class _CompleteProfile extends StatelessWidget {
  const _CompleteProfile();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Icon(
              Icons.assignment_ind_outlined,
              size: 56,
              color: AppColors.red,
            ),
            const SizedBox(height: 16),
            Text(
              'Antes de armar tu rutina',
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(
              'Cuéntanos sobre ti: con tu edad, medidas, experiencia, objetivo '
              'y tiempo disponible calculamos tus series, repeticiones y '
              'descansos. Toma menos de 2 minutos.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => context.push(Routes.profile),
                icon: const Icon(Icons.arrow_forward),
                label: const Text('Completar mi perfil'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileSummary extends StatelessWidget {
  const _ProfileSummary(this.profile);
  final PhysicalProfile profile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    String num1(double v) => v.toStringAsFixed(1).replaceAll('.', ',');
    final weight = profile.weightKg!;
    final facts = <(IconData, String)>[
      (Icons.cake_outlined, '${profile.age} años · ${profile.sex!.label}'),
      (
        Icons.monitor_weight_outlined,
        '${weight == weight.roundToDouble() ? weight.toInt() : num1(weight)} kg · '
            '${profile.heightCm} cm · IMC ${num1(profile.bmi!)}',
      ),
      (Icons.trending_up, profile.level!.label),
      (Icons.flag_outlined, profile.goal!.label),
      (
        Icons.event_available_outlined,
        '${profile.daysPerWeek} ${profile.daysPerWeek == 1 ? 'día' : 'días'} por semana · '
            '${profile.minutesPerSession} min',
      ),
      (
        Icons.healing_outlined,
        profile.injuries.isEmpty
            ? 'Sin lesiones'
            : profile.injuries.map((c) => injuryLabels[c] ?? c).join(', '),
      ),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 8, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Tu perfil', style: theme.textTheme.titleLarge),
                ),
                TextButton.icon(
                  onPressed: () => context.push(Routes.profile),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Editar'),
                ),
              ],
            ),
            for (final (icon, text) in facts)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    Icon(icon, size: 20, color: AppColors.red),
                    const SizedBox(width: 12),
                    Expanded(child: Text(text)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _NoRoutinesYet extends StatelessWidget {
  const _NoRoutinesYet();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Icon(
              Icons.calendar_month_outlined,
              size: 44,
              color: AppColors.grey,
            ),
            const SizedBox(height: 12),
            Text('Aún no tienes rutinas', style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(
              'Muy pronto podrás armarlas eligiendo ejercicios del catálogo.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

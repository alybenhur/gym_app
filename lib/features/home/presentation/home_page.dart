import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';

import '../../auth/application/auth_controller.dart';
import '../../auth/domain/app_user.dart';
import '../../../shared/widgets/auth_layout.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).value;
    if (user == null) return const Scaffold();

    final features = user.isStaff ? _staffFeatures(user.role) : _clientFeatures;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        titleSpacing: 16,
        title: const BrandLogo(height: 40),
        actions: [
          IconButton(
            tooltip: 'Cerrar sesión',
            icon: const Icon(Icons.logout),
            onPressed: () => _confirmLogout(context, ref),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            // Deslizar hacia abajo actualiza la membresía (por ejemplo, tras pagar).
            child: RefreshIndicator(
              onRefresh: () =>
                  ref.read(authControllerProvider.notifier).refreshUser(),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    'Hola, ${user.firstName}',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 12),
                  user.isStaff
                      ? _RoleCard(user: user)
                      : _MembershipCard(user.membership),
                  const SizedBox(height: 24),
                  Text(
                    user.isStaff ? 'ADMINISTRACIÓN' : 'TU ENTRENAMIENTO',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: AppColors.grey,
                      fontSize: 18,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 12),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: MediaQuery.sizeOf(context).width > 600
                          ? 4
                          : 2,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      mainAxisExtent: 148,
                    ),
                    itemCount: features.length,
                    itemBuilder: (_, i) => _FeatureTile(features[i]),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Cerrar sesión?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cerrar sesión'),
          ),
        ],
      ),
    );
    if (ok == true) await ref.read(authControllerProvider.notifier).logout();
  }

  static const _clientFeatures = [
    _Feature(Icons.calendar_month_outlined, 'Mis rutinas', Routes.routines),
    _Feature(Icons.insights_outlined, 'Mi progreso', Routes.progress),
    _Feature(Icons.fitness_center, 'Ejercicios', Routes.exercises),
    _Feature(Icons.card_membership_outlined, 'Membresía', Routes.membership),
    _Feature(Icons.qr_code_2, 'Mi QR de ingreso', Routes.myQr),
  ];

  static List<_Feature> _staffFeatures(UserRole role) => [
    const _Feature(Icons.qr_code_scanner, 'Escanear ingreso', Routes.scan),
    const _Feature(
      Icons.how_to_reg_outlined,
      'Ingresos de hoy',
      Routes.todayCheckIns,
    ),
    const _Feature(
      Icons.point_of_sale_outlined,
      'Pagos en caja',
      Routes.payments,
    ),
    const _Feature(Icons.people_outline, 'Clientes', Routes.clients),
    if (role == UserRole.admin) ...const [
      _Feature(Icons.sell_outlined, 'Planes y precios', Routes.plans),
      _Feature(
        Icons.video_library_outlined,
        'Catálogo de ejercicios',
        Routes.exercises,
      ),
      _Feature(Icons.campaign_outlined, 'Notificaciones'),
    ],
  ];
}

class _Feature {
  const _Feature(this.icon, this.label, [this.route]);
  final IconData icon;
  final String label;

  /// Pantalla a la que lleva; null mientras no esté implementada.
  final String? route;
}

class _FeatureTile extends StatelessWidget {
  const _FeatureTile(this.feature);
  final _Feature feature;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: CustomPaint(
        painter: const _CornerStripes(),
        child: InkWell(
          onTap: feature.route != null
              ? () => context.push(feature.route!)
              : () => ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('${feature.label} estará disponible pronto.'),
                  ),
                ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(feature.icon, size: 32, color: theme.colorScheme.primary),
                const Spacer(),
                Text(
                  feature.label,
                  style: theme.textTheme.titleSmall,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (feature.route == null) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Próximamente',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Diagonales de la marca en la esquina de las tarjetas (como en el fondo del login).
class _CornerStripes extends CustomPainter {
  const _CornerStripes();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.red.withValues(alpha: 0.35)
      ..strokeWidth = 2;
    for (var i = 0; i < 3; i++) {
      final o = 18.0 + i * 9;
      canvas.drawLine(Offset(size.width - o, 0), Offset(size.width, o), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _MembershipCard extends StatelessWidget {
  const _MembershipCard(this.membership);
  final Membership membership;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final active = membership.isActive;
    final until = membership.accessUntil;
    final detail = membership.hasTimeAccess
        ? '${membership.currentPlanType == 'TRIAL' ? 'Prueba gratis' : 'Activa'} hasta el '
              '${MaterialLocalizations.of(context).formatMediumDate(until!)}'
        : membership.entriesAvailable > 0
        ? 'Te quedan ${membership.entriesAvailable} entradas'
        : 'Aún no tienes un plan activo';
    return Card(
      color: active
          ? AppColors.green.withValues(alpha: 0.16)
          : scheme.surfaceContainerHigh,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: active
              ? AppColors.green.withValues(alpha: 0.6)
              : scheme.outlineVariant,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Icon(
              active ? Icons.verified_outlined : Icons.info_outline,
              size: 36,
              color: active ? AppColors.success : scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Tu membresía', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(detail),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoleCard extends StatelessWidget {
  const _RoleCard({required this.user});
  final AppUser user;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      color: theme.colorScheme.secondaryContainer,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        leading: const Icon(Icons.admin_panel_settings_outlined, size: 36),
        title: Text(user.fullName, style: theme.textTheme.titleMedium),
        subtitle: Text('${user.role.label} · ${user.email}'),
      ),
    );
  }
}

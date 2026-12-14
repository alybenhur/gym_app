import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/format.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/domain/app_user.dart';
import '../../check_in/data/check_in_repository.dart';
import '../../check_in/domain/check_in_models.dart';
import '../../check_in/presentation/check_in_result_view.dart';
import '../../payments/domain/payment_models.dart';
import '../../payments/presentation/membership_text.dart';
import '../data/clients_repository.dart';

typedef _ClientData = (AppUser, List<PaymentRecord>, List<CheckInEntry>);

/// Ficha de un cliente: acceso, acciones de recepción e historial.
class ClientDetailPage extends ConsumerStatefulWidget {
  const ClientDetailPage({super.key, required this.userId});

  final String userId;

  @override
  ConsumerState<ClientDetailPage> createState() => _ClientDetailPageState();
}

class _ClientDetailPageState extends ConsumerState<ClientDetailPage> {
  late Future<_ClientData> _future = _load();
  bool _busy = false;

  Future<_ClientData> _load() async {
    final repo = ref.read(clientsRepositoryProvider);
    final results = await Future.wait([
      repo.get(widget.userId),
      repo.payments(widget.userId),
      repo.checkIns(widget.userId),
    ]);
    return (
      results[0] as AppUser,
      results[1] as List<PaymentRecord>,
      results[2] as List<CheckInEntry>,
    );
  }

  Future<void> _reload() async {
    final next = _load();
    setState(() {
      _future = next;
    });
    await next.then((_) {}, onError: (_) {});
  }

  void _showError(Object e) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(ApiException.from(e).message)));
  }

  Future<void> _pay(AppUser user) async {
    final created = await context.push<bool>(Routes.newPayment, extra: user);
    if (created == true && mounted) await _reload();
  }

  Future<void> _checkIn(AppUser user) async {
    setState(() => _busy = true);
    try {
      final result = await ref.read(checkInRepositoryProvider).manual(user.id);
      if (!mounted) return;
      final pay = await showCheckInResult(
        context,
        result: result,
        offerPayment: true,
      );
      if (pay && mounted) {
        await _pay(user);
      } else if (mounted) {
        await _reload();
      }
    } catch (e) {
      if (mounted) _showError(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleBlocked(AppUser user) async {
    final block = !user.blocked;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(block ? '¿Bloquear la cuenta?' : '¿Activar la cuenta?'),
        content: Text(
          block
              ? '${user.fullName} no podrá iniciar sesión ni ingresar al gimnasio. '
                    'Se cerrarán sus sesiones abiertas.'
              : '${user.fullName} podrá volver a usar la app y a ingresar.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(block ? 'Bloquear' : 'Activar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _update(
      () => ref.read(clientsRepositoryProvider).update(user.id, blocked: block),
    );
  }

  Future<void> _changeRole(AppUser user) async {
    final role = await showDialog<UserRole>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Cambiar rol'),
        children: [
          for (final r in UserRole.values)
            ListTile(
              leading: Icon(
                r == user.role
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                color: r == user.role ? AppColors.red : AppColors.grey,
              ),
              title: Text(r.label),
              subtitle: Text(switch (r) {
                UserRole.client => 'Usa la app para entrenar',
                UserRole.reception => 'Escanea ingresos y cobra en caja',
                UserRole.admin => 'Acceso total, incluidos precios y roles',
              }),
              onTap: () => Navigator.pop(context, r),
            ),
        ],
      ),
    );
    if (role == null || role == user.role || !mounted) return;
    await _update(
      () => ref.read(clientsRepositoryProvider).update(user.id, role: role),
    );
  }

  Future<void> _update(Future<AppUser> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) await _reload();
    } catch (e) {
      if (mounted) _showError(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final me = ref.watch(authControllerProvider).value;
    final loc = MaterialLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Cliente')),
      body: SafeArea(
        child: FutureBuilder<_ClientData>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        ApiException.from(snapshot.error!).message,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      FilledButton.tonal(
                        onPressed: _reload,
                        child: const Text('Reintentar'),
                      ),
                    ],
                  ),
                ),
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final (user, payments, visits) = snapshot.data!;
            final isAdmin = me?.role == UserRole.admin;
            final isSelf = me?.id == user.id;
            final m = user.membership;

            return RefreshIndicator(
              onRefresh: _reload,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 32,
                        backgroundColor:
                            theme.colorScheme.surfaceContainerHighest,
                        foregroundColor: AppColors.white,
                        child: Text(
                          user.initials,
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              user.fullName,
                              style: theme.textTheme.titleLarge,
                            ),
                            Text(
                              [
                                user.role.label,
                                if (user.blocked) 'Bloqueado',
                              ].join(' · '),
                              style: TextStyle(
                                color: user.blocked
                                    ? theme.colorScheme.error
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Card(
                    child: Column(
                      children: [
                        ListTile(
                          leading: const Icon(Icons.mail_outline),
                          title: Text(user.email),
                        ),
                        if (user.phone != null)
                          ListTile(
                            leading: const Icon(Icons.phone_outlined),
                            title: Text(user.phone!),
                          ),
                        if (user.createdAt != null)
                          ListTile(
                            leading: const Icon(Icons.event_outlined),
                            title: Text(
                              'Registrado el ${loc.formatMediumDate(user.createdAt!)}',
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (!user.isStaff) ...[
                    const SizedBox(height: 12),
                    Card(
                      color: m.isActive
                          ? theme.colorScheme.primaryContainer
                          : theme.colorScheme.surfaceContainerHigh,
                      child: ListTile(
                        contentPadding: const EdgeInsets.all(16),
                        leading: Icon(
                          m.isActive
                              ? Icons.verified_outlined
                              : Icons.info_outline,
                          size: 32,
                        ),
                        title: const Text('Acceso'),
                        subtitle: Text(membershipSummary(context, m)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _busy || user.blocked
                                ? null
                                : () => _pay(user),
                            icon: const Icon(Icons.point_of_sale_outlined),
                            label: const Text('Cobrar'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(52),
                              foregroundColor: AppColors.white,
                            ),
                            onPressed: _busy || user.blocked
                                ? null
                                : () => _checkIn(user),
                            icon: const Icon(Icons.how_to_reg_outlined),
                            label: const Text('Registrar ingreso'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      key: const Key('client.measurements'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        foregroundColor: AppColors.white,
                      ),
                      onPressed: _busy
                          ? null
                          : () => context.push(
                              Routes.clientMeasurements(user.id),
                              extra: user.firstName,
                            ),
                      icon: const Icon(Icons.straighten),
                      label: const Text('Registrar medidas'),
                    ),
                  ],
                  if (isAdmin && !isSelf) ...[
                    const SizedBox(height: 24),
                    Text('Administración', style: theme.textTheme.titleMedium),
                    const SizedBox(height: 8),
                    Card(
                      child: Column(
                        children: [
                          ListTile(
                            enabled: !_busy,
                            leading: const Icon(Icons.badge_outlined),
                            title: const Text('Cambiar rol'),
                            subtitle: Text(user.role.label),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => _changeRole(user),
                          ),
                          const Divider(height: 1),
                          ListTile(
                            enabled: !_busy,
                            leading: Icon(
                              user.blocked
                                  ? Icons.lock_open_outlined
                                  : Icons.block,
                              color: user.blocked
                                  ? AppColors.success
                                  : theme.colorScheme.error,
                            ),
                            title: Text(
                              user.blocked
                                  ? 'Activar cuenta'
                                  : 'Bloquear cuenta',
                              style: TextStyle(
                                color: user.blocked
                                    ? AppColors.success
                                    : theme.colorScheme.error,
                              ),
                            ),
                            onTap: () => _toggleBlocked(user),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (!user.isStaff) ...[
                    const SizedBox(height: 24),
                    Text('Pagos', style: theme.textTheme.titleMedium),
                    if (payments.isEmpty) _Empty('Sin pagos registrados'),
                    for (final p in payments.take(10))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(p.method.icon, color: AppColors.grey),
                        title: Text(p.planName),
                        subtitle: Text(
                          [
                            if (p.createdAt != null)
                              loc.formatMediumDate(p.createdAt!),
                            p.method.label,
                          ].join(' · '),
                        ),
                        trailing: Text(formatCop(p.amount)),
                      ),
                    const SizedBox(height: 16),
                    Text('Ingresos', style: theme.textTheme.titleMedium),
                    if (visits.isEmpty) _Empty('Sin ingresos registrados'),
                    for (final v in visits.take(10))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          v.isManual
                              ? Icons.person_search_outlined
                              : Icons.qr_code_2,
                          color: AppColors.grey,
                        ),
                        title: Text(loc.formatMediumDate(v.checkedInAt)),
                        subtitle: Text(v.source?.label ?? ''),
                        trailing: Text(
                          loc.formatTimeOfDay(
                            TimeOfDay.fromDateTime(v.checkedInAt),
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Text(
      text,
      style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/format.dart';
import '../../auth/application/auth_controller.dart';
import '../data/payments_repository.dart';
import '../domain/payment_models.dart';
import 'membership_text.dart';

/// Cliente: estado de su membresía, planes con precios e historial de pagos.
class MyMembershipPage extends ConsumerStatefulWidget {
  const MyMembershipPage({super.key});

  @override
  ConsumerState<MyMembershipPage> createState() => _MyMembershipPageState();
}

class _MyMembershipPageState extends ConsumerState<MyMembershipPage> {
  late Future<(List<Plan>, List<PaymentRecord>)> _future = _load();

  Future<(List<Plan>, List<PaymentRecord>)> _load() async {
    final repo = ref.read(paymentsRepositoryProvider);
    // De paso se actualiza el estado del usuario (puede haber pagado en recepción).
    await ref.read(authControllerProvider.notifier).refreshUser();
    return (await repo.plans(), await repo.mine());
  }

  Future<void> _refresh() async {
    final next = _load();
    setState(() {
      _future = next;
    });
    await next.then((_) {}, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = ref.watch(authControllerProvider).value;
    final loc = MaterialLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Membresía')),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: FutureBuilder<(List<Plan>, List<PaymentRecord>)>(
            future: _future,
            builder: (context, snapshot) {
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (user != null)
                    Card(
                      color: user.membership.isActive
                          ? theme.colorScheme.primaryContainer
                          : theme.colorScheme.surfaceContainerHigh,
                      child: ListTile(
                        contentPadding: const EdgeInsets.all(16),
                        leading: Icon(
                          user.membership.isActive
                              ? Icons.verified_outlined
                              : Icons.info_outline,
                          size: 36,
                        ),
                        title: const Text('Tu acceso'),
                        subtitle: Text(
                          membershipSummary(context, user.membership),
                        ),
                      ),
                    ),
                  const SizedBox(height: 24),
                  Text('Planes', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    'Paga en la recepción del gimnasio y tu acceso se activa al instante.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (snapshot.hasError)
                    Text(
                      ApiException.from(snapshot.error!).message,
                      style: TextStyle(color: theme.colorScheme.error),
                    )
                  else if (!snapshot.hasData)
                    const Center(child: CircularProgressIndicator())
                  else ...[
                    for (final p in snapshot.data!.$1)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Card(
                          child: ListTile(
                            title: Text(p.name),
                            subtitle: Text(
                              p.description?.isNotEmpty == true
                                  ? p.description!
                                  : p.summary,
                            ),
                            trailing: Text(
                              formatCop(p.price),
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: AppColors.red,
                              ),
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: 16),
                    Text('Tus pagos', style: theme.textTheme.titleMedium),
                    const SizedBox(height: 8),
                    if (snapshot.data!.$2.isEmpty)
                      Text(
                        'Aún no tienes pagos registrados.',
                        style: TextStyle(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    for (final pay in snapshot.data!.$2)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(pay.method.icon, color: AppColors.grey),
                        title: Text(pay.planName),
                        subtitle: Text(
                          [
                            if (pay.createdAt != null)
                              loc.formatMediumDate(pay.createdAt!),
                            pay.method.label,
                          ].join(' · '),
                        ),
                        trailing: Text(formatCop(pay.amount)),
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
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/format.dart';
import '../data/payments_repository.dart';
import '../domain/payment_models.dart';

/// Caja del día: total recibido por medio de pago y lista de pagos.
class CashDeskPage extends ConsumerStatefulWidget {
  const CashDeskPage({super.key});

  @override
  ConsumerState<CashDeskPage> createState() => _CashDeskPageState();
}

class _CashDeskPageState extends ConsumerState<CashDeskPage> {
  late Future<DailyPayments> _future = _fetch();

  Future<DailyPayments> _fetch() =>
      ref.read(paymentsRepositoryProvider).today();

  Future<void> _refresh() async {
    final next = _fetch();
    setState(() {
      _future = next;
    });
    await next.then((_) {}, onError: (_) {});
  }

  Future<void> _newPayment() async {
    final created = await context.push<bool>(Routes.newPayment);
    if (created == true && mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final loc = MaterialLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Pagos en caja')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _newPayment,
        icon: const Icon(Icons.add),
        label: const Text('Registrar pago'),
      ),
      body: SafeArea(
        child: FutureBuilder<DailyPayments>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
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
                        onPressed: _refresh,
                        child: const Text('Reintentar'),
                      ),
                    ],
                  ),
                ),
              );
            }
            final day = snapshot.data!;
            return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Total de hoy',
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            formatCop(day.total),
                            style: theme.textTheme.displaySmall?.copyWith(
                              color: AppColors.red,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 16),
                          for (final m in PaymentMethod.values)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Row(
                                children: [
                                  Icon(m.icon, size: 20, color: AppColors.grey),
                                  const SizedBox(width: 8),
                                  Expanded(child: Text(m.label)),
                                  Text(
                                    formatCop(day.byMethod[m] ?? 0),
                                    style: theme.textTheme.titleSmall,
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    day.items.length == 1
                        ? '1 pago hoy'
                        : '${day.items.length} pagos hoy',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  if (day.items.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'Todavía no hay pagos registrados hoy.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  for (final p in day.items) ...[
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        backgroundColor:
                            theme.colorScheme.surfaceContainerHighest,
                        foregroundColor: AppColors.white,
                        child: Icon(p.method.icon, size: 20),
                      ),
                      title: Text(p.clientName ?? 'Cliente'),
                      subtitle: Text(
                        [
                          p.planName,
                          p.method.label,
                          if (p.reference != null) '#${p.reference}',
                          if (p.registeredByName != null)
                            'recibió ${p.registeredByName}',
                        ].join(' · '),
                      ),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            formatCop(p.amount),
                            style: theme.textTheme.titleSmall,
                          ),
                          if (p.createdAt != null)
                            Text(
                              loc.formatTimeOfDay(
                                TimeOfDay.fromDateTime(p.createdAt!),
                              ),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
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

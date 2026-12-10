import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/auth_layout.dart';
import '../../auth/domain/app_user.dart';
import '../../clients/presentation/client_search.dart';
import '../data/payments_repository.dart';
import '../domain/payment_models.dart';
import 'membership_text.dart';

/// Caja: registra un pago recibido en el gimnasio y activa el acceso del cliente.
class NewPaymentPage extends ConsumerStatefulWidget {
  const NewPaymentPage({super.key, this.initialClient});

  /// Cliente ya elegido (por ejemplo, desde un ingreso rechazado).
  final AppUser? initialClient;

  @override
  ConsumerState<NewPaymentPage> createState() => _NewPaymentPageState();
}

class _NewPaymentPageState extends ConsumerState<NewPaymentPage> {
  late AppUser? _client = widget.initialClient;
  late final Future<List<Plan>> _plans = ref
      .read(paymentsRepositoryProvider)
      .plans();
  Plan? _plan;
  PaymentMethod _method = PaymentMethod.cash;
  final _reference = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _reference.dispose();
    super.dispose();
  }

  Future<void> _pickClient() async {
    final user = await pickClient(context);
    if (user != null) setState(() => _client = user);
  }

  Future<void> _submit() async {
    final client = _client!;
    final plan = _plan!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirmar pago'),
        content: Text(
          '${formatCop(plan.price)} en ${_method.label.toLowerCase()}\n'
          '${plan.name} para ${client.fullName}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() {
      _saving = true;
      _error = null;
    });
    final PaymentResult result;
    try {
      result = await ref
          .read(paymentsRepositoryProvider)
          .pay(
            userId: client.id,
            planId: plan.id,
            method: _method,
            reference: _method == PaymentMethod.cash ? null : _reference.text,
          );
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = ApiException.from(e).message;
          _saving = false;
        });
      }
      return;
    }
    if (!mounted) return;
    // El pago ya quedó: se quita el indicador antes de mostrar el resultado.
    setState(() => _saving = false);
    await _showSuccess(result);
    if (mounted) context.pop(true);
  }

  Future<void> _showSuccess(PaymentResult result) {
    final theme = Theme.of(context);
    return showModalBottomSheet<void>(
      context: context,
      isDismissible: false,
      backgroundColor: theme.colorScheme.surfaceContainerHigh,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.success.withValues(alpha: 0.16),
                  border: Border.all(color: AppColors.success, width: 3),
                ),
                child: const Icon(
                  Icons.check_rounded,
                  size: 52,
                  color: AppColors.success,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Pago registrado',
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: AppColors.success,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                formatCop(result.payment.amount),
                style: theme.textTheme.headlineMedium,
              ),
              const SizedBox(height: 4),
              Text(
                '${result.payment.planName} · ${result.client.fullName}',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge,
              ),
              const SizedBox(height: 8),
              Text(
                membershipSummary(context, result.client.membership),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Listo'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final client = _client;
    final plan = _plan;
    final ready = client != null && plan != null && !_saving;

    return Scaffold(
      appBar: AppBar(title: const Text('Registrar pago')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const _Step('1', 'Cliente'),
            Card(
              child: ListTile(
                onTap: _saving ? null : _pickClient,
                leading: const Icon(Icons.person_outline),
                title: Text(client?.fullName ?? 'Elegir cliente'),
                subtitle: client == null
                    ? null
                    : Text(membershipSummary(context, client.membership)),
                trailing: Icon(
                  client == null ? Icons.chevron_right : Icons.edit_outlined,
                ),
              ),
            ),
            const SizedBox(height: 24),
            const _Step('2', 'Plan'),
            FutureBuilder<List<Plan>>(
              future: _plans,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Text(
                    ApiException.from(snapshot.error!).message,
                    style: TextStyle(color: theme.colorScheme.error),
                  );
                }
                if (!snapshot.hasData) {
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                return Column(
                  children: [
                    for (final p in snapshot.data!)
                      _PlanOption(
                        plan: p,
                        selected: p.id == plan?.id,
                        onTap: _saving
                            ? null
                            : () => setState(() {
                                _plan = p;
                                _error = null;
                              }),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 24),
            const _Step('3', 'Medio de pago'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final m in PaymentMethod.values)
                  ChoiceChip(
                    avatar: Icon(m.icon, size: 18),
                    label: Text(m.label),
                    selected: _method == m,
                    onSelected: _saving
                        ? null
                        : (_) => setState(() => _method = m),
                  ),
              ],
            ),
            if (_method != PaymentMethod.cash) ...[
              const SizedBox(height: 16),
              TextField(
                controller: _reference,
                enabled: !_saving,
                decoration: InputDecoration(
                  labelText: _method == PaymentMethod.transfer
                      ? 'Número de la transferencia (opcional)'
                      : 'Número del voucher (opcional)',
                  prefixIcon: const Icon(Icons.tag),
                ),
              ),
            ],
          ],
        ),
      ),
      // El error va junto al botón: así se ve aunque el formulario esté desplazado.
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[
                ErrorBanner(_error!),
                const SizedBox(height: 8),
              ],
              FilledButton(
                onPressed: ready ? _submit : null,
                child: _saving
                    ? const SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      )
                    : Text(
                        plan == null
                            ? 'Registrar pago'
                            : 'Registrar pago · ${formatCop(plan.price)}',
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step(this.number, this.title);
  final String number;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          CircleAvatar(
            radius: 12,
            backgroundColor: AppColors.red,
            foregroundColor: AppColors.white,
            child: Text(number, style: const TextStyle(fontSize: 12)),
          ),
          const SizedBox(width: 8),
          Text(title, style: Theme.of(context).textTheme.titleMedium),
        ],
      ),
    );
  }
}

class _PlanOption extends StatelessWidget {
  const _PlanOption({required this.plan, required this.selected, this.onTap});
  final Plan plan;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected
            ? AppColors.redDark
            : theme.colorScheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: selected ? AppColors.red : theme.colorScheme.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  color: selected ? AppColors.white : AppColors.grey,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(plan.name, style: theme.textTheme.titleMedium),
                      Text(
                        plan.summary,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  formatCop(plan.price),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

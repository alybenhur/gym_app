import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/format.dart';
import '../../../shared/widgets/auth_layout.dart';
import '../data/payments_repository.dart';
import '../domain/payment_models.dart';

/// Administrador: planes a la venta y sus precios.
class PlansAdminPage extends ConsumerStatefulWidget {
  const PlansAdminPage({super.key});

  @override
  ConsumerState<PlansAdminPage> createState() => _PlansAdminPageState();
}

class _PlansAdminPageState extends ConsumerState<PlansAdminPage> {
  late Future<List<Plan>> _future = _fetch();

  Future<List<Plan>> _fetch() =>
      ref.read(paymentsRepositoryProvider).plans(includeInactive: true);

  void _refresh() => setState(() {
    _future = _fetch();
  });

  Future<void> _edit([Plan? plan]) async {
    final saved = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => PlanFormPage(plan: plan)));
    if (saved == true && mounted) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Planes y precios')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: const Text('Nuevo plan'),
      ),
      body: SafeArea(
        child: FutureBuilder<List<Plan>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(
                child: Text(ApiException.from(snapshot.error!).message),
              );
            }
            final plans = snapshot.data!;
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              children: [
                Text(
                  'Los cambios de precio aplican a los pagos nuevos; los ya registrados '
                  'conservan el precio con que se pagaron.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                for (final p in plans)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      child: ListTile(
                        onTap: () => _edit(p),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        title: Text(p.name),
                        subtitle: Text(
                          p.active
                              ? p.summary
                              : '${p.summary} · No está a la venta',
                        ),
                        trailing: Text(
                          formatCop(p.price),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: p.active ? AppColors.white : AppColors.grey,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Crear o editar un plan.
class PlanFormPage extends ConsumerStatefulWidget {
  const PlanFormPage({super.key, this.plan});

  final Plan? plan;

  @override
  ConsumerState<PlanFormPage> createState() => _PlanFormPageState();
}

class _PlanFormPageState extends ConsumerState<PlanFormPage> {
  final _formKey = GlobalKey<FormState>();
  late PlanType _type = widget.plan?.type ?? PlanType.monthly;
  late final _name = TextEditingController(text: widget.plan?.name);
  late final _price = TextEditingController(
    text: widget.plan?.price.toString(),
  );
  late final _description = TextEditingController(
    text: widget.plan?.description,
  );
  late final _months = TextEditingController(
    text: '${widget.plan?.months ?? 1}',
  );
  late final _entries = TextEditingController(
    text: '${widget.plan?.entries ?? 10}',
  );
  late final _validity = TextEditingController(
    text: '${widget.plan?.validityDays ?? 30}',
  );
  late bool _active = widget.plan?.active ?? true;
  bool _saving = false;
  String? _error;

  bool get _isNew => widget.plan == null;

  @override
  void dispose() {
    for (final c in [
      _name,
      _price,
      _description,
      _months,
      _entries,
      _validity,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String? Function(String?) _intIn(int min, int max) => (v) {
    final n = int.tryParse(v ?? '');
    if (n == null || n < min || n > max) return 'Entre $min y $max';
    return null;
  };

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    final fields = <String, dynamic>{
      'name': _name.text.trim(),
      'price': int.parse(_price.text),
      'description': _description.text.trim(),
      'active': _active,
      if (_type == PlanType.monthly) 'months': int.parse(_months.text),
      if (_type == PlanType.entryPack) ...{
        'entries': int.parse(_entries.text),
        'validityDays': int.parse(_validity.text),
      },
    };
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repo = ref.read(paymentsRepositoryProvider);
      if (_isNew) {
        await repo.createPlan({...fields, 'type': _type.code});
      } else {
        await repo.updatePlan(widget.plan!.id, fields);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = ApiException.from(e).message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 16);
    final digits = [FilteringTextInputFormatter.digitsOnly];
    return Scaffold(
      appBar: AppBar(title: Text(_isNew ? 'Nuevo plan' : 'Editar plan')),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_error != null) ...[ErrorBanner(_error!), gap],
              if (_isNew) ...[
                SegmentedButton<PlanType>(
                  segments: [
                    for (final t in PlanType.values)
                      ButtonSegment(
                        value: t,
                        label: Text(t.label, textAlign: TextAlign.center),
                      ),
                  ],
                  selected: {_type},
                  onSelectionChanged: (s) => setState(() => _type = s.first),
                ),
                gap,
              ],
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Nombre'),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Ingresa el nombre'
                    : null,
              ),
              gap,
              TextFormField(
                controller: _price,
                keyboardType: TextInputType.number,
                inputFormatters: digits,
                decoration: const InputDecoration(
                  labelText: 'Precio',
                  prefixText: '\$ ',
                ),
                validator: _intIn(0, 100000000),
              ),
              if (_type == PlanType.monthly) ...[
                gap,
                TextFormField(
                  controller: _months,
                  keyboardType: TextInputType.number,
                  inputFormatters: digits,
                  decoration: const InputDecoration(
                    labelText: 'Meses calendario',
                  ),
                  validator: _intIn(1, 12),
                ),
              ],
              if (_type == PlanType.entryPack) ...[
                gap,
                TextFormField(
                  controller: _entries,
                  keyboardType: TextInputType.number,
                  inputFormatters: digits,
                  decoration: const InputDecoration(
                    labelText: 'Número de entradas',
                  ),
                  validator: _intIn(1, 100),
                ),
                gap,
                TextFormField(
                  controller: _validity,
                  keyboardType: TextInputType.number,
                  inputFormatters: digits,
                  decoration: const InputDecoration(
                    labelText: 'Vigencia en días',
                    helperText: 'Cuenta desde el día de la compra',
                  ),
                  validator: _intIn(1, 365),
                ),
              ],
              gap,
              TextFormField(
                controller: _description,
                maxLength: 200,
                decoration: const InputDecoration(
                  labelText: 'Descripción (opcional)',
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('A la venta'),
                subtitle: const Text(
                  'Si lo desactivas, no aparece para cobrar',
                ),
                value: _active,
                onChanged: (v) => setState(() => _active = v),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  )
                : const Text('Guardar'),
          ),
        ),
      ),
    );
  }
}

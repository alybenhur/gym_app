import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/application/auth_controller.dart';
import '../../workout/presentation/progress_page.dart' show shortDate;
import '../data/measurements_repository.dart';
import '../domain/measurement_models.dart';
import 'measure_guide.dart';

/// Registrar medidas de un día, con la guía de dónde medir cada perímetro.
/// Con [clientId], recepción registra las medidas de ese cliente.
class MeasurementFormPage extends ConsumerStatefulWidget {
  const MeasurementFormPage({super.key, this.clientId, this.clientName});

  final String? clientId;
  final String? clientName;

  @override
  ConsumerState<MeasurementFormPage> createState() =>
      _MeasurementFormPageState();
}

class _MeasurementFormPageState extends ConsumerState<MeasurementFormPage> {
  final _form = GlobalKey<FormState>();
  final _controllers = {
    for (final m in Measure.values) m: TextEditingController(),
  };
  final _focus = {for (final m in Measure.values) m: FocusNode()};
  final _notes = TextEditingController();
  late DateTime _day;
  Measure _selected = Measure.weight;
  List<BodyMeasurement> _history = const [];
  bool _saving = false;

  MeasurementsRepository get _repo => ref.read(measurementsRepositoryProvider);

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _day = DateTime(now.year, now.month, now.day);
    for (final e in _focus.entries) {
      e.value.addListener(() {
        if (e.value.hasFocus) setState(() => _selected = e.key);
      });
    }
    _loadHistory();
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    for (final f in _focus.values) {
      f.dispose();
    }
    _notes.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    try {
      final h = await _repo.list(clientId: widget.clientId);
      if (!mounted) return;
      setState(() => _history = h);
      _fillFromDay();
    } catch (_) {
      // Sin historial solo faltan las pistas del registro anterior.
    }
  }

  BodyMeasurement? get _sameDay =>
      _history.where((h) => h.day == _day).firstOrNull;

  /// Si ya hay medidas ese día, se cargan para editarlas.
  void _fillFromDay() {
    final existing = _sameDay;
    if (existing == null) return;
    for (final m in Measure.values) {
      final v = existing.values[m];
      _controllers[m]!.text = v == null ? '' : formatNumber(v);
    }
    _notes.text = existing.notes ?? '';
  }

  /// Último valor anterior a [_day] para mostrarlo como referencia.
  double? _previous(Measure m) => _history
      .where((h) => h.day.isBefore(_day) && h.values.containsKey(m))
      .firstOrNull
      ?.values[m];

  Future<void> _pickDay() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(now.year - 5, now.month, now.day),
      lastDate: now,
      helpText: 'Fecha de la medición',
    );
    if (picked == null || !mounted) return;
    setState(() => _day = DateTime(picked.year, picked.month, picked.day));
    _fillFromDay();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    final values = <Measure, double>{
      for (final m in Measure.values)
        if (parseNumber(_controllers[m]!.text) != null)
          m: parseNumber(_controllers[m]!.text)!,
    };
    final messenger = ScaffoldMessenger.of(context);
    if (values.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Escribe al menos una medida')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await _repo.save(
        day: _day,
        values: values,
        notes: _notes.text,
        clientId: widget.clientId,
      );
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Medidas guardadas')),
      );
      context.pop(true);
      // El peso más reciente también actualiza el perfil del cliente.
      if (widget.clientId == null && values.containsKey(Measure.weight)) {
        ref.read(authControllerProvider.notifier).refreshUser();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      messenger.showSnackBar(
        SnackBar(content: Text(ApiException.from(e).message)),
      );
    }
  }

  String? _validate(Measure m, String? text) {
    if (text == null || text.trim().isEmpty) return null;
    final v = parseNumber(text);
    if (v == null) return 'Escribe un número';
    if (v < m.min || v > m.max) {
      return 'Entre ${formatNumber(m.min)} y ${formatNumber(m.max)} ${m.unit}';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final isToday = _day == DateTime(now.year, now.month, now.day);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.clientName == null
              ? 'Registrar medidas'
              : 'Medidas de ${widget.clientName}',
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 112,
                            child: MeasureGuide(
                              selected: _selected == Measure.weight
                                  ? null
                                  : _selected,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'CÓMO MEDIR',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: AppColors.red,
                                    letterSpacing: 1.2,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _selected.label,
                                  key: const Key('measure.guideTitle'),
                                  style: theme.textTheme.titleLarge,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  _selected.how,
                                  style: theme.textTheme.bodyMedium,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'Usa una cinta métrica flexible, ajustada '
                                  'sin apretar la piel. Mide cada 2 a 4 '
                                  'semanas, siempre igual.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: AppColors.grey,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                    leading: const Icon(Icons.event_outlined),
                    title: Text(
                      isToday ? 'Hoy, ${shortDate(_day)}' : shortDate(_day),
                    ),
                    subtitle: _sameDay == null
                        ? null
                        : const Text(
                            'Ya hay medidas ese día: se reemplazarán con estas',
                          ),
                    trailing: TextButton(
                      onPressed: _saving ? null : _pickDay,
                      child: const Text('Cambiar fecha'),
                    ),
                  ),
                  const SizedBox(height: 4),
                  for (final m in Measure.values) ...[
                    TextFormField(
                      key: Key('measure.${m.name}'),
                      controller: _controllers[m],
                      focusNode: _focus[m],
                      enabled: !_saving,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                        LengthLimitingTextInputFormatter(5),
                      ],
                      textInputAction: m == Measure.values.last
                          ? TextInputAction.done
                          : TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: m.label,
                        suffixText: m.unit,
                        helperText: _previous(m) == null
                            ? null
                            : 'Anterior: ${formatNumber(_previous(m)!)} ${m.unit}',
                      ),
                      validator: (t) => _validate(m, t),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextFormField(
                    controller: _notes,
                    enabled: !_saving,
                    maxLength: 300,
                    decoration: const InputDecoration(
                      labelText: 'Notas (opcional)',
                      hintText: 'Ej.: medido en la tarde',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          color: AppColors.black,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            key: const Key('measure.save'),
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Guardando…' : 'Guardar medidas'),
          ),
        ),
      ),
    );
  }
}

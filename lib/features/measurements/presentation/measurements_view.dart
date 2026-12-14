import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/line_chart.dart';
import '../../workout/presentation/progress_page.dart'
    show ProgressErrorView, shortDate;
import '../data/measurements_repository.dart';
import '../domain/measurement_models.dart';

/// Días sin medirse a partir de los cuales se sugiere una nueva medición.
const _remindAfterDays = 28;

/// Pestaña "Medidas" de Mi progreso.
class MeasurementsView extends ConsumerStatefulWidget {
  const MeasurementsView({super.key});

  @override
  ConsumerState<MeasurementsView> createState() => _MeasurementsViewState();
}

class _MeasurementsViewState extends ConsumerState<MeasurementsView>
    with AutomaticKeepAliveClientMixin {
  List<BodyMeasurement>? _history;
  ApiException? _error;
  Measure? _chart;

  MeasurementsRepository get _repo => ref.read(measurementsRepositoryProvider);

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final h = await _repo.list();
      if (mounted) setState(() => _history = h);
    } catch (e) {
      if (mounted) setState(() => _error = ApiException.from(e));
    }
  }

  Future<void> _add() async {
    final saved = await context.push<bool>(Routes.newMeasurement);
    if (saved == true) await _load();
  }

  Future<void> _delete(BodyMeasurement m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Borrar medición'),
        content: Text('Se borrarán las medidas del ${shortDate(m.day)}.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Borrar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _repo.delete(m.id);
      await _load();
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(ApiException.from(e).message)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final history = _history;
    if (history == null) {
      return Center(
        child: _error == null
            ? const CircularProgressIndicator()
            : ProgressErrorView(_error!, onRetry: _load),
      );
    }
    final available = [
      for (final m in Measure.values)
        if (history.any((h) => h.values.containsKey(m))) m,
    ];
    final chart = available.contains(_chart)
        ? _chart!
        : (available.isEmpty ? null : available.first);
    final reading = weightWaistReading(history);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          if (history.isEmpty)
            _Empty(onAdd: _add)
          else ...[
            FilledButton.icon(
              key: const Key('measurements.add'),
              onPressed: _add,
              icon: const Icon(Icons.straighten),
              label: const Text('Registrar medidas'),
            ),
            const SizedBox(height: 12),
            _LatestCard(history),
            if (reading != null) ...[
              const SizedBox(height: 12),
              _ReadingCard(reading),
            ],
            if (chart != null) ...[
              const SizedBox(height: 12),
              _ChartCard(
                history: history,
                available: available,
                selected: chart,
                onSelect: (m) => setState(() => _chart = m),
              ),
            ],
            const SizedBox(height: 24),
            Text(
              'REGISTROS',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: AppColors.grey,
                fontSize: 18,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 8),
            for (final m in history)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text(shortDate(m.day)),
                  subtitle: Text(
                    [
                          for (final e in m.values.entries)
                            '${e.key == Measure.weight ? '' : '${e.key.label} '}'
                                '${formatNumber(e.value)} ${e.key.unit}',
                        ].join(' · ') +
                        (m.byStaff ? '\nRegistrada en recepción' : ''),
                  ),
                  trailing: IconButton(
                    key: Key('measurement.delete.${m.id}'),
                    tooltip: 'Borrar',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _delete(m),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const Icon(Icons.straighten, size: 44, color: AppColors.red),
            const SizedBox(height: 12),
            Text(
              'Lleva el control de tu cuerpo',
              style: theme.textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Registra tu peso y tus perímetros cada 2 a 4 semanas, siempre '
              'de la misma forma. Así verás si estás ganando músculo o '
              'perdiendo grasa.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.grey,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('measurements.add'),
              onPressed: onAdd,
              icon: const Icon(Icons.straighten),
              label: const Text('Registrar mis primeras medidas'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Última medición con el cambio respecto a la anterior.
class _LatestCard extends StatelessWidget {
  const _LatestCard(this.history);
  final List<BodyMeasurement> history;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final last = history.first;
    final today = DateTime.now();
    final days = DateTime(
      today.year,
      today.month,
      today.day,
    ).difference(last.day).inDays;
    final ago = switch (days) {
      0 => 'hoy',
      1 => 'ayer',
      _ => 'hace $days días',
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Última medición · ${shortDate(last.day)} ($ago)',
              style: theme.textTheme.titleMedium,
            ),
            if (days >= _remindAfterDays) ...[
              const SizedBox(height: 4),
              Text(
                'Ya pasaron $days días: es buen momento para medirte otra vez.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.warning,
                ),
              ),
            ],
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, c) {
                final width = (c.maxWidth - 12) / 2;
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final e in last.values.entries)
                      SizedBox(
                        width: width,
                        child: _Value(
                          measure: e.key,
                          value: e.value,
                          change: changeFromPrevious(history, e.key),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _Value extends StatelessWidget {
  const _Value({required this.measure, required this.value, this.change});
  final Measure measure;
  final double value;
  final MeasureChange? change;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = change;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          measure.label,
          style: theme.textTheme.bodySmall?.copyWith(color: AppColors.grey),
        ),
        Text(
          '${formatNumber(value)} ${measure.unit}',
          style: theme.textTheme.titleLarge,
        ),
        if (c != null)
          Row(
            children: [
              Icon(
                switch (c.trend) {
                  Trend.up => Icons.arrow_upward,
                  Trend.down => Icons.arrow_downward,
                  Trend.same => Icons.remove,
                },
                size: 14,
                color: c.trend == Trend.same ? AppColors.grey : AppColors.white,
              ),
              const SizedBox(width: 2),
              Flexible(
                child: Text(
                  c.text,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: c.trend == Trend.same
                        ? AppColors.grey
                        : AppColors.white,
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class _ReadingCard extends StatelessWidget {
  const _ReadingCard(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: const Icon(Icons.lightbulb_outline, color: AppColors.green),
      title: Text(text, key: const Key('measurements.reading')),
      subtitle: const Padding(
        padding: EdgeInsets.only(top: 4),
        child: Text('Comparando tu primera y tu última medición.'),
      ),
    ),
  );
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({
    required this.history,
    required this.available,
    required this.selected,
    required this.onSelect,
  });

  final List<BodyMeasurement> history;
  final List<Measure> available;
  final Measure selected;
  final ValueChanged<Measure> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final points = [
      for (final h in history.reversed)
        if (h.values[selected] != null) (h.day, h.values[selected]!),
    ];
    final overall = changeOverall(history, selected);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Evolución', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final m in available)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(m.label),
                        selected: m == selected,
                        onSelected: (_) => onSelect(m),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SimpleLineChart(
              points: points,
              format: formatNumber,
              dateLabel: shortDate,
            ),
            const SizedBox(height: 8),
            Text(
              overall == null
                  ? 'Con dos mediciones o más verás cómo cambia.'
                  : 'Desde el ${shortDate(points.first.$1)}: ${overall.text}',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'Cambios menores a ${formatNumber(selected.noise)} '
              '${selected.unit} se cuentan como "sin cambio": están dentro '
              'del margen de error de la medición.',
              style: theme.textTheme.bodySmall?.copyWith(color: AppColors.grey),
            ),
          ],
        ),
      ),
    );
  }
}

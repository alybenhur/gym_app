import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../data/check_in_repository.dart';
import '../domain/check_in_models.dart';

/// Lista de los ingresos registrados hoy, del más reciente al más antiguo.
class TodayCheckInsPage extends ConsumerStatefulWidget {
  const TodayCheckInsPage({super.key});

  @override
  ConsumerState<TodayCheckInsPage> createState() => _TodayCheckInsPageState();
}

class _TodayCheckInsPageState extends ConsumerState<TodayCheckInsPage> {
  late Future<List<CheckInEntry>> _future = _fetch();

  Future<List<CheckInEntry>> _fetch() =>
      ref.read(checkInRepositoryProvider).today();

  Future<void> _refresh() async {
    final next = _fetch();
    setState(() {
      _future = next;
    });
    await next.catchError((_) => const <CheckInEntry>[]);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final loc = MaterialLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Ingresos de hoy')),
      // SafeArea: en horizontal la barra de navegación de Android tapa el borde.
      body: SafeArea(
        child: FutureBuilder<List<CheckInEntry>>(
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
            final items = snapshot.data!;
            return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 8),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: Row(
                      children: [
                        Text(
                          '${items.length}',
                          style: theme.textTheme.displaySmall?.copyWith(
                            color: AppColors.red,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          items.length == 1 ? 'ingreso hoy' : 'ingresos hoy',
                          style: theme.textTheme.titleMedium,
                        ),
                      ],
                    ),
                  ),
                  if (items.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        'Todavía no hay ingresos registrados hoy.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  for (final item in items) ...[
                    ListTile(
                      leading: CircleAvatar(
                        backgroundColor:
                            theme.colorScheme.surfaceContainerHighest,
                        foregroundColor: AppColors.white,
                        child: Text(item.person?.initials ?? '?'),
                      ),
                      title: Text(item.person?.fullName ?? 'Cliente'),
                      subtitle: Text(
                        [
                          item.source?.label,
                          if (item.isManual) 'Sin QR',
                        ].whereType<String>().join(' · '),
                      ),
                      trailing: Text(
                        loc.formatTimeOfDay(
                          TimeOfDay.fromDateTime(item.checkedInAt),
                        ),
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                    const Divider(height: 1, indent: 72),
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

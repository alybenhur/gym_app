import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/domain/app_user.dart';
import '../../payments/presentation/membership_text.dart';
import '../data/clients_repository.dart';
import 'client_search.dart';

/// Lista de clientes con búsqueda y filtros (recepción y administrador).
class ClientsPage extends ConsumerStatefulWidget {
  const ClientsPage({super.key});

  @override
  ConsumerState<ClientsPage> createState() => _ClientsPageState();
}

class _ClientsPageState extends ConsumerState<ClientsPage> {
  final _search = TextEditingController();
  Timer? _debounce;
  ClientFilter _filter = ClientFilter.all;
  ClientPage? _page;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final query = _search.text;
    final filter = _filter;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await ref
          .read(clientsRepositoryProvider)
          .list(query: query, filter: filter);
      // Se descarta si mientras tanto cambió la búsqueda o el filtro.
      if (mounted && query == _search.text && filter == _filter) {
        setState(() => _page = page);
      }
    } catch (e) {
      if (mounted) setState(() => _error = ApiException.from(e).message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _load);
  }

  Future<void> _open(AppUser user) async {
    await context.push('${Routes.clients}/${user.id}');
    if (mounted) await _load(); // pudo cambiar su plan, rol o estado
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isAdmin =
        ref.watch(authControllerProvider).value?.role == UserRole.admin;
    final filters = ClientFilter.values.where(
      (f) => f != ClientFilter.staff || isAdmin,
    );
    final page = _page;

    return Scaffold(
      appBar: AppBar(title: const Text('Clientes')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: TextField(
                controller: _search,
                onChanged: _onSearch,
                textInputAction: TextInputAction.search,
                decoration: const InputDecoration(
                  labelText: 'Buscar',
                  hintText: 'Nombre, correo o celular',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
            ),
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  for (final f in filters)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(f.label),
                        selected: _filter == f,
                        onSelected: (_) {
                          setState(() => _filter = f);
                          _load();
                        },
                      ),
                    ),
                ],
              ),
            ),
            if (_loading)
              const LinearProgressIndicator(minHeight: 2)
            else
              const SizedBox(height: 2),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  _error!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            if (page != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    page.total == 1 ? '1 persona' : '${page.total} personas',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _load,
                child: page == null || page.items.isEmpty
                    ? ListView(
                        children: [
                          if (page != null)
                            Padding(
                              padding: const EdgeInsets.all(32),
                              child: Text(
                                'No hay personas con este filtro.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                        ],
                      )
                    : ListView.separated(
                        itemCount: page.items.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, i) {
                          final user = page.items[i];
                          return ListTile(
                            onTap: () => _open(user),
                            leading: CircleAvatar(
                              backgroundColor:
                                  theme.colorScheme.surfaceContainerHighest,
                              foregroundColor: AppColors.white,
                              child: Text(user.initials),
                            ),
                            title: Text(user.fullName),
                            subtitle: Text(
                              user.isStaff
                                  ? user.role.label
                                  : membershipSummary(context, user.membership),
                            ),
                            trailing: user.blocked
                                ? const _BlockedChip()
                                : user.isStaff
                                ? null
                                : AccessChip(user.membership),
                          );
                        },
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BlockedChip extends StatelessWidget {
  const _BlockedChip();

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.error;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color),
      ),
      child: Text('Bloqueado', style: TextStyle(color: color, fontSize: 12)),
    );
  }
}

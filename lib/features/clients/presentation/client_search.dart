import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/domain/app_user.dart';
import '../../check_in/data/check_in_repository.dart';

/// Buscador de clientes por nombre, correo o celular. Lo usan recepción y caja.
class ClientSearch extends ConsumerStatefulWidget {
  const ClientSearch({super.key, required this.onSelected});

  final ValueChanged<AppUser> onSelected;

  @override
  ConsumerState<ClientSearch> createState() => _ClientSearchState();
}

class _ClientSearchState extends ConsumerState<ClientSearch> {
  final _search = TextEditingController();
  Timer? _debounce;
  List<AppUser> _results = const [];
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _find('');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => _find(value));
  }

  Future<void> _find(String query) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final users = await ref
          .read(checkInRepositoryProvider)
          .searchClients(query);
      if (mounted && _search.text.trim() == query.trim()) {
        setState(() => _results = users);
      }
    } catch (e) {
      if (mounted) setState(() => _error = ApiException.from(e).message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: TextField(
            controller: _search,
            onChanged: _onChanged,
            textInputAction: TextInputAction.search,
            decoration: const InputDecoration(
              labelText: 'Buscar cliente',
              hintText: 'Nombre, correo o celular',
              prefixIcon: Icon(Icons.search),
            ),
          ),
        ),
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              _error!,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        Expanded(
          child: _results.isEmpty && !_loading && _error == null
              ? Center(
                  child: Text(
                    'No se encontraron clientes',
                    style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                  ),
                )
              : ListView.separated(
                  itemCount: _results.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final user = _results[i];
                    return ListTile(
                      onTap: () => widget.onSelected(user),
                      leading: CircleAvatar(
                        backgroundColor:
                            theme.colorScheme.surfaceContainerHighest,
                        foregroundColor: AppColors.white,
                        child: Text(
                          user.firstName.isEmpty
                              ? '?'
                              : user.firstName[0].toUpperCase(),
                        ),
                      ),
                      title: Text(user.fullName),
                      subtitle: Text(user.phone ?? user.email),
                      trailing: AccessChip(user.membership),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

/// "Activo" / "Sin plan" según el acceso del cliente.
class AccessChip extends StatelessWidget {
  const AccessChip(this.membership, {super.key});
  final Membership membership;

  @override
  Widget build(BuildContext context) {
    final active = membership.isActive;
    final color = active ? AppColors.success : AppColors.grey;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color),
      ),
      child: Text(
        active ? 'Activo' : 'Sin plan',
        style: TextStyle(color: color, fontSize: 12),
      ),
    );
  }
}

/// Abre el buscador en pantalla completa y devuelve el cliente elegido.
Future<AppUser?> pickClient(BuildContext context) {
  return Navigator.of(context).push<AppUser>(
    MaterialPageRoute(
      builder: (context) => Scaffold(
        appBar: AppBar(title: const Text('Elegir cliente')),
        body: SafeArea(
          child: ClientSearch(onSelected: (u) => Navigator.of(context).pop(u)),
        ),
      ),
    ),
  );
}

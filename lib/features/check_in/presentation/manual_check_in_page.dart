import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/router/app_router.dart';
import '../../auth/domain/app_user.dart';
import '../../clients/presentation/client_search.dart';
import '../data/check_in_repository.dart';
import 'check_in_result_view.dart';

/// Ingreso sin QR: recepción busca al cliente por nombre, correo o celular.
class ManualCheckInPage extends ConsumerWidget {
  const ManualCheckInPage({super.key});

  Future<void> _checkIn(
    BuildContext context,
    WidgetRef ref,
    AppUser user,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Registrar ingreso'),
        content: Text('¿Registrar el ingreso de ${user.fullName}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Registrar'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;

    try {
      final result = await ref.read(checkInRepositoryProvider).manual(user.id);
      if (!context.mounted) return;
      final pay = await showCheckInResult(
        context,
        result: result,
        offerPayment: true,
      );
      if (pay && context.mounted) {
        await context.push(Routes.newPayment, extra: user);
      }
    } catch (e) {
      if (context.mounted) {
        await showCheckInResult(context, error: ApiException.from(e));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ingreso sin QR')),
      body: SafeArea(
        child: ClientSearch(onSelected: (user) => _checkIn(context, ref, user)),
      ),
    );
  }
}

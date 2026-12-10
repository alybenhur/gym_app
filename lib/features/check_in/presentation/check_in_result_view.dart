import 'package:flutter/material.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../domain/check_in_models.dart';

/// Hoja con el resultado de un ingreso: verde si entra, ámbar si ya entró hoy,
/// rojo si se rechaza. Pensada para leerse de un vistazo en recepción.
///
/// Con [offerPayment], si se rechaza por falta de plan muestra "Registrar pago";
/// devuelve true cuando recepción lo elige.
Future<bool> showCheckInResult(
  BuildContext context, {
  CheckInResult? result,
  ApiException? error,
  bool offerPayment = false,
}) async {
  final pay = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
        child: CheckInResultView(
          result: result,
          error: error,
          onDone: () => Navigator.of(context).pop(false),
          onPay: offerPayment && result?.code == CheckInCode.noAccess
              ? () => Navigator.of(context).pop(true)
              : null,
        ),
      ),
    ),
  );
  return pay ?? false;
}

class CheckInResultView extends StatelessWidget {
  const CheckInResultView({
    super.key,
    this.result,
    this.error,
    this.onDone,
    this.onPay,
  }) : assert(result != null || error != null);

  final CheckInResult? result;
  final ApiException? error;
  final VoidCallback? onDone;

  /// Si no es null, se muestra el botón "Registrar pago".
  final VoidCallback? onPay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = result;
    final (IconData icon, Color color, String title) = switch (r?.code) {
      CheckInCode.allowed => (
        Icons.check_rounded,
        AppColors.success,
        'Ingreso permitido',
      ),
      CheckInCode.alreadyCheckedIn => (
        Icons.history_rounded,
        AppColors.warning,
        'Ya ingresó hoy',
      ),
      CheckInCode.accountBlocked => (
        Icons.block_rounded,
        theme.colorScheme.error,
        'Cuenta bloqueada',
      ),
      CheckInCode.noAccess => (
        Icons.close_rounded,
        theme.colorScheme.error,
        'Ingreso rechazado',
      ),
      null => (
        Icons.qr_code_2_rounded,
        theme.colorScheme.error,
        'QR no válido',
      ),
    };

    final details = <String>[
      if (r?.source != null) r!.source!.label,
      if (r?.accessUntil != null)
        'Acceso hasta el ${MaterialLocalizations.of(context).formatMediumDate(r!.accessUntil!)}',
      if (r != null &&
          (r.entriesRemaining > 0 || r.source == CheckInSource.entryPack))
        r.entriesRemaining == 1
            ? 'Le queda 1 entrada'
            : 'Le quedan ${r.entriesRemaining} entradas',
      if (r?.code == CheckInCode.noAccess)
        'Debe pagar un plan o pase para ingresar',
      if (r == null) error!.message,
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 96,
          height: 96,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.16),
            shape: BoxShape.circle,
            border: Border.all(color: color, width: 3),
          ),
          child: Icon(icon, size: 56, color: color),
        ),
        const SizedBox(height: 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (r != null) ...[
          const SizedBox(height: 8),
          Text(
            r.person.fullName,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge,
          ),
        ],
        const SizedBox(height: 12),
        for (final line in details)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              line,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        const SizedBox(height: 24),
        if (onPay != null) ...[
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: onPay,
              icon: const Icon(Icons.point_of_sale_outlined),
              label: const Text('Registrar pago'),
            ),
          ),
          const SizedBox(height: 8),
        ],
        SizedBox(
          width: double.infinity,
          child: onPay == null
              ? FilledButton(onPressed: onDone, child: const Text('Listo'))
              : OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    foregroundColor: AppColors.white,
                  ),
                  onPressed: onDone,
                  child: const Text('Cerrar'),
                ),
        ),
      ],
    );
  }
}

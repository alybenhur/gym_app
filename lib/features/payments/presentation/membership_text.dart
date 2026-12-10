import 'package:flutter/material.dart';

import '../../auth/domain/app_user.dart';

/// Estado del acceso en una línea, para recepción y caja.
String membershipSummary(BuildContext context, Membership m) {
  final loc = MaterialLocalizations.of(context);
  final parts = <String>[
    if (m.hasTimeAccess)
      '${m.currentPlanType == 'TRIAL' ? 'Prueba gratis' : 'Activa'} hasta el '
          '${loc.formatMediumDate(m.accessUntil!)}',
    if (m.entriesAvailable > 0)
      m.entriesAvailable == 1
          ? '1 entrada disponible'
          : '${m.entriesAvailable} entradas disponibles',
  ];
  return parts.isEmpty ? 'Sin plan activo' : parts.join(' · ');
}

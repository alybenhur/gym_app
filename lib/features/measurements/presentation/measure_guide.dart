import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../domain/measurement_models.dart';

/// Figura 3D de frente con las líneas donde se toma cada perímetro. La línea
/// de [selected] se resalta.
class MeasureGuide extends StatelessWidget {
  const MeasureGuide({super.key, this.selected});

  final Measure? selected;

  /// Proporción de la imagen (ancho / alto).
  static const aspectRatio = 480 / 860;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: aspectRatio,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            'assets/guides/medidas.webp',
            fit: BoxFit.cover,
            semanticLabel: selected == null
                ? 'Figura con los puntos de medida'
                : 'Dónde medir: ${selected!.label}',
          ),
          CustomPaint(painter: _GuidePainter(selected)),
        ],
      ),
    ),
  );
}

class _GuidePainter extends CustomPainter {
  _GuidePainter(this.selected);

  final Measure? selected;

  @override
  void paint(Canvas canvas, Size size) {
    for (final m in Measure.girths) {
      final guide = m.guide;
      if (guide == null) continue;
      final on = m == selected;
      final a = Offset(guide.$1.dx * size.width, guide.$1.dy * size.height);
      final b = Offset(guide.$2.dx * size.width, guide.$2.dy * size.height);
      final paint = Paint()
        ..color = on ? AppColors.red : AppColors.red.withValues(alpha: 0.35)
        ..strokeWidth = on ? 4 : 2
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(a, b, paint);
      if (on) {
        final dot = Paint()..color = AppColors.white;
        canvas
          ..drawCircle(a, 3.5, dot)
          ..drawCircle(b, 3.5, dot);
      }
    }
  }

  @override
  bool shouldRepaint(_GuidePainter old) => old.selected != selected;
}

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// Gráfica de línea simple para series en el tiempo (medidas y fuerza).
/// Con [compact] no dibuja etiquetas: sirve como mini gráfica.
class SimpleLineChart extends StatelessWidget {
  const SimpleLineChart({
    super.key,
    required this.points,
    this.height = 160,
    this.compact = false,
    this.format,
    this.dateLabel,
  });

  /// Puntos en orden cronológico.
  final List<(DateTime, double)> points;
  final double height;
  final bool compact;
  final String Function(double)? format;
  final String Function(DateTime)? dateLabel;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(
      context,
    ).textTheme.labelSmall?.copyWith(color: AppColors.grey);
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _LinePainter(
          points: points,
          compact: compact,
          labelStyle: style ?? const TextStyle(fontSize: 11),
          format: format ?? (v) => v.toStringAsFixed(1),
          dateLabel: dateLabel,
        ),
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter({
    required this.points,
    required this.compact,
    required this.labelStyle,
    required this.format,
    this.dateLabel,
  });

  final List<(DateTime, double)> points;
  final bool compact;
  final TextStyle labelStyle;
  final String Function(double) format;
  final String Function(DateTime)? dateLabel;

  TextPainter _text(String s) => TextPainter(
    text: TextSpan(text: s, style: labelStyle),
    textDirection: TextDirection.ltr,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    final values = points.map((p) => p.$2);
    var lo = values.reduce((a, b) => a < b ? a : b);
    var hi = values.reduce((a, b) => a > b ? a : b);
    if (hi - lo < 1e-6) {
      lo -= 1;
      hi += 1;
    }
    final pad = (hi - lo) * 0.15;
    lo -= pad;
    hi += pad;

    final left = compact ? 4.0 : 40.0;
    final right = compact ? 4.0 : 12.0;
    final top = compact ? 4.0 : 18.0;
    final bottom = compact ? 4.0 : 20.0;
    final w = size.width - left - right;
    final h = size.height - top - bottom;

    final t0 = points.first.$1.millisecondsSinceEpoch.toDouble();
    final t1 = points.last.$1.millisecondsSinceEpoch.toDouble();
    Offset at((DateTime, double) p) {
      final x = points.length == 1 || t1 == t0
          ? left + w / 2
          : left + w * (p.$1.millisecondsSinceEpoch - t0) / (t1 - t0);
      final y = top + h * (1 - (p.$2 - lo) / (hi - lo));
      return Offset(x, y);
    }

    if (!compact) {
      final grid = Paint()
        ..color = AppColors.grey.withValues(alpha: 0.18)
        ..strokeWidth = 1;
      for (final f in [0.0, 0.5, 1.0]) {
        final y = top + h * f;
        canvas.drawLine(Offset(left, y), Offset(left + w, y), grid);
        final label = _text(format(hi - (hi - lo) * f));
        label.paint(
          canvas,
          Offset(left - label.width - 6, y - label.height / 2),
        );
      }
      if (dateLabel != null) {
        final first = _text(dateLabel!(points.first.$1));
        first.paint(canvas, Offset(left, size.height - first.height));
        if (points.length > 1) {
          final last = _text(dateLabel!(points.last.$1));
          last.paint(
            canvas,
            Offset(left + w - last.width, size.height - last.height),
          );
        }
      }
    }

    final offsets = points.map(at).toList();
    if (offsets.length > 1) {
      final path = Path()..moveTo(offsets.first.dx, offsets.first.dy);
      for (final o in offsets.skip(1)) {
        path.lineTo(o.dx, o.dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = AppColors.red
          ..style = PaintingStyle.stroke
          ..strokeWidth = compact ? 2 : 2.5
          ..strokeJoin = StrokeJoin.round,
      );
    }
    final dot = Paint()..color = AppColors.red;
    for (final (i, o) in offsets.indexed) {
      final isLast = i == offsets.length - 1;
      if (compact && !isLast) continue;
      canvas.drawCircle(o, isLast ? 4.5 : 3, dot);
    }
    if (!compact) {
      final last = _text(format(points.last.$2));
      final o = offsets.last;
      final dx = (o.dx - last.width / 2).clamp(left, left + w - last.width);
      last.paint(canvas, Offset(dx, o.dy - last.height - 6));
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.points != points || old.compact != compact;
}

import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'store.dart';

const colorLow = Color(0xFFE06C6C);
const colorHigh = Color(0xFFD1A94A);
const colorInRange = Color(0xFF9DB8F0);
const colorGood = Color(0xFF66A567);

String hm(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// Şeker grafiği. Yana kaydırınca geçmişe gider, dokununca değeri gösterir.
class GlucoseChart extends StatefulWidget {
  final List<Reading> readings;
  final DateTime start;
  final DateTime end;
  final void Function(Duration delta) onPan;
  const GlucoseChart({
    super.key,
    required this.readings,
    required this.start,
    required this.end,
    required this.onPan,
  });

  @override
  State<GlucoseChart> createState() => _GlucoseChartState();
}

class _GlucoseChartState extends State<GlucoseChart> {
  int? selectedMs;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final plotWidth = math.max(1.0, box.maxWidth - _ChartPainter.left);
      final spanMs = widget.end.difference(widget.start).inMilliseconds;

      void select(Offset p) {
        if (widget.readings.isEmpty) return;
        final t = widget.start.millisecondsSinceEpoch +
            ((p.dx - _ChartPainter.left) / plotWidth * spanMs).round();
        var best = widget.readings.first;
        for (final r in widget.readings) {
          if ((r.timeMs - t).abs() < (best.timeMs - t).abs()) best = r;
        }
        setState(() => selectedMs = best.timeMs);
      }

      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (d) => select(d.localPosition),
        onDoubleTap: () => setState(() => selectedMs = null),
        onLongPressStart: (d) => select(d.localPosition),
        onLongPressMoveUpdate: (d) => select(d.localPosition),
        // Parmağı sağa sürüklemek geçmişi gösterir.
        onHorizontalDragUpdate: (d) => widget.onPan(Duration(
            milliseconds: (-d.delta.dx / plotWidth * spanMs).round())),
        child: CustomPaint(
          size: Size(box.maxWidth, box.maxHeight),
          painter: _ChartPainter(
            readings: widget.readings,
            start: widget.start,
            end: widget.end,
            selectedMs: selectedMs,
            settings: AppSettings.instance,
            scheme: Theme.of(context).colorScheme,
          ),
        ),
      );
    });
  }
}

class _ChartPainter extends CustomPainter {
  static const double left = 34;
  static const double bottom = 20;

  final List<Reading> readings;
  final DateTime start;
  final DateTime end;
  final int? selectedMs;
  final AppSettings settings;
  final ColorScheme scheme;

  _ChartPainter({
    required this.readings,
    required this.start,
    required this.end,
    required this.selectedMs,
    required this.settings,
    required this.scheme,
  });

  Color _color(double v) {
    if (v < settings.targetLow) return colorLow;
    if (v > settings.targetHigh) return colorHigh;
    return scheme.brightness == Brightness.dark ? colorInRange : scheme.primary;
  }

  void _text(Canvas canvas, String s, Offset at,
      {bool center = false, Color? color, double size = 11}) {
    final tp = TextPainter(
      text: TextSpan(
          text: s,
          style: TextStyle(fontSize: size, color: color ?? scheme.onSurfaceVariant)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(center ? at.dx - tp.width / 2 : at.dx, at.dy - tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width - left;
    final height = size.height - bottom;
    var top = 220.0;
    for (final r in readings) {
      if (r.mgdl + 20 > top) top = r.mgdl + 20;
    }
    final a = start.millisecondsSinceEpoch;
    final span = end.millisecondsSinceEpoch - a;

    double x(int ms) => left + (ms - a) / span * width;
    double y(double v) => height - v / top * height;

    // Hedef bandı
    canvas.drawRect(
      Rect.fromLTRB(left, y(settings.targetHigh), size.width, y(settings.targetLow)),
      Paint()..color = colorGood.withAlpha(28),
    );

    final grid = Paint()..color = scheme.outlineVariant.withAlpha(90);
    final step = settings.useMgdl ? 50.0 : 3 * 18.0182;
    for (var v = 0.0; v <= top; v += step) {
      canvas.drawLine(Offset(left, y(v)), Offset(size.width, y(v)), grid);
      _text(canvas, settings.formatMgdl(v), Offset(2, math.max(6.0, y(v))));
    }

    // Saat çizgileri
    final hours = span / 3600000;
    final stepMin = hours <= 1.5
        ? 15
        : hours <= 3.5
            ? 30
            : hours <= 7
                ? 60
                : hours <= 13
                    ? 180
                    : hours <= 25
                        ? 360
                        : 1440;
    var t = DateTime(start.year, start.month, start.day);
    while (t.isBefore(end)) {
      if (!t.isBefore(start)) {
        final px = x(t.millisecondsSinceEpoch);
        canvas.drawLine(Offset(px, 0), Offset(px, height), grid);
        _text(canvas, stepMin >= 1440 ? '${t.day}.${t.month}' : hm(t),
            Offset(px, height + 10), center: true);
      }
      t = t.add(Duration(minutes: stepMin));
    }

    canvas.save();
    canvas.clipRect(Rect.fromLTRB(left, 0, size.width, height));
    final line = Paint()
      ..strokeWidth = hours > 13 ? 2 : 3
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < readings.length; i++) {
      final r = readings[i];
      final p = Offset(x(r.timeMs), y(r.mgdl));
      final joinsPrev = i > 0 && r.timeMs - readings[i - 1].timeMs <= 5 * 60000;
      final joinsNext =
          i + 1 < readings.length && readings[i + 1].timeMs - r.timeMs <= 5 * 60000;
      if (joinsPrev) {
        final q = readings[i - 1];
        line.color = _color((r.mgdl + q.mgdl) / 2);
        canvas.drawLine(Offset(x(q.timeMs), y(q.mgdl)), p, line);
      } else if (!joinsNext) {
        canvas.drawCircle(p, 2, Paint()..color = _color(r.mgdl));
      }
    }

    for (final r in readings) {
      if (r.timeMs != selectedMs) continue;
      final px = x(r.timeMs);
      canvas.drawLine(Offset(px, 0), Offset(px, height), Paint()..color = scheme.onSurface);
      canvas.drawCircle(Offset(px, y(r.mgdl)), 5, Paint()..color = _color(r.mgdl));
      final tx = px.clamp(left + 50.0, math.max(left + 50.0, size.width - 50.0)).toDouble();
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(tx, 12), width: 100, height: 22),
            const Radius.circular(8)),
        Paint()..color = scheme.inverseSurface,
      );
      _text(canvas, '${hm(r.time)}  ${settings.format(r)}', Offset(tx, 12),
          center: true, color: scheme.onInverseSurface, size: 13);
      break;
    }
    canvas.restore();

    if (readings.isEmpty) {
      _text(canvas, 'Bu aralıkta veri yok', Offset(left + width / 2, height / 2),
          center: true, size: 14);
    }
  }

  // Birim ve tema da değişebildiği için her seferinde yeniden çiz.
  @override
  bool shouldRepaint(_ChartPainter old) => true;
}

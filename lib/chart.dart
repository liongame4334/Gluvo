import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'calibration.dart';
import 'insulin.dart';
import 'l10n.dart';
import 'midnight.dart';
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

  /// Doluysa son ölçümden ileriye kaba eğilim çizgisi çizilir (mg/dL/dk).
  final double? velocity;
  final List<Dose> doses;
  final List<CalPoint> fingersticks;
  const GlucoseChart({
    super.key,
    required this.readings,
    required this.start,
    required this.end,
    required this.onPan,
    this.velocity,
    this.doses = const [],
    this.fingersticks = const [],
  });

  @override
  State<GlucoseChart> createState() => _GlucoseChartState();
}

class _GlucoseChartState extends State<GlucoseChart> {
  int? selectedMs;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final plotWidth = math.max(1.0, box.maxWidth);
      final spanMs = widget.end.difference(widget.start).inMilliseconds;

      void select(Offset p) {
        if (widget.readings.isEmpty) return;
        final t = widget.start.millisecondsSinceEpoch +
            (p.dx / plotWidth * spanMs).round();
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
            velocity: widget.velocity,
            doses: widget.doses,
            fingersticks: widget.fingersticks,
            settings: AppSettings.instance,
            scheme: Theme.of(context).colorScheme,
          ),
        ),
      );
    });
  }
}

class _ChartPainter extends CustomPainter {
  static const double bottom = 20;

  final List<Reading> readings;
  final DateTime start;
  final DateTime end;
  final int? selectedMs;
  final double? velocity;
  final List<Dose> doses;
  final List<CalPoint> fingersticks;
  final AppSettings settings;
  final ColorScheme scheme;

  _ChartPainter({
    required this.readings,
    required this.start,
    required this.end,
    required this.selectedMs,
    required this.velocity,
    required this.doses,
    required this.fingersticks,
    required this.settings,
    required this.scheme,
  });

  Color _color(double v) {
    if (settings.midnight) {
      if (v < settings.targetLow) return midnightLow;
      if (v > settings.targetHigh) return midnightHigh;
      return midnightInRange;
    }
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
    final width = size.width;
    final height = size.height - bottom;
    var top = 230.0;
    for (final r in readings) {
      // Gece Mavisi'nde son değerin etiketi için üstte daha fazla boşluk.
      final room = settings.midnight ? 45 : 20;
      if (r.mgdl + room > top) top = r.mgdl + room;
    }
    for (final p in fingersticks) {
      if (p.timeMs >= start.millisecondsSinceEpoch && p.y + 30 > top) top = p.y + 30;
    }
    final a = start.millisecondsSinceEpoch;
    final span = end.millisecondsSinceEpoch - a;

    double x(int ms) => (ms - a) / span * width;
    double y(double v) => height - v / top * height;

    // Hedef bandı
    canvas.drawRect(
      Rect.fromLTRB(0, y(settings.targetHigh), size.width, y(settings.targetLow)),
      Paint()..color = colorGood.withAlpha(28),
    );

    final grid = Paint()..color = scheme.outlineVariant.withAlpha(90);
    final step = settings.useMgdl ? 50.0 : 3 * 18.0182;
    for (var v = 0.0; v <= top; v += step) {
      // Etiket çizginin üstünde, grafiğin içinde durur.
      canvas.drawLine(Offset(0, y(v)), Offset(10, y(v)), grid);
      canvas.drawLine(Offset(52, y(v)), Offset(size.width, y(v)), grid);
      _text(canvas, settings.formatMgdl(v), Offset(20, y(v)));
    }

    // Saat çizgileri
    // Aralık seçimi tahmin boşluğunu saymaz.
    final hours = span / 3600000 / (velocity == null ? 1 : 7 / 6);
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
    canvas.clipRect(Rect.fromLTRB(0, 0, size.width, height));
    if (settings.midnight) _midnightBackdrop(canvas, x, y, width, height);
    final line = Paint()
      ..strokeWidth = hours > 13 ? 2.5 : 4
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

    _prediction(canvas, x, y, span);
    _entries(canvas, x, y, height, span);

    if (settings.midnight) _latestMarker(canvas, x, y, width, height);

    for (final r in readings) {
      if (r.timeMs != selectedMs) continue;
      final px = x(r.timeMs);
      canvas.drawLine(Offset(px, 0), Offset(px, height), Paint()..color = scheme.onSurface);
      canvas.drawCircle(Offset(px, y(r.mgdl)), 5, Paint()..color = _color(r.mgdl));
      final tx = px.clamp(50.0, math.max(50.0, size.width - 50.0)).toDouble();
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
      _text(canvas, tr('Bu aralıkta veri yok'), Offset(width / 2, height / 2),
          center: true, size: 14);
    }
  }

  /// Gece Mavisi: kesikli hedef çizgileri ve eğrinin altında renk geçişi.
  void _midnightBackdrop(Canvas canvas, double Function(int) x, double Function(double) y,
      double width, double height) {
    final dash = Paint()
      ..color = midnightGood.withAlpha(150)
      ..strokeWidth = 1.5;
    for (final limit in [settings.targetLow, settings.targetHigh]) {
      for (var px = 0.0; px < width; px += 12) {
        canvas.drawLine(Offset(px, y(limit)), Offset(px + 7, y(limit)), dash);
      }
    }

    if (height <= 0) return;
    final split = (y(settings.targetHigh) / height).clamp(0.0, 1.0).toDouble();
    final fill = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          midnightHigh.withAlpha(80),
          midnightHigh.withAlpha(25),
          midnightInRange.withAlpha(25),
          midnightInRange.withAlpha(0),
        ],
        stops: [0, split, split, 1],
      ).createShader(Rect.fromLTRB(0, 0, width, height));

    var first = 0;
    for (var i = 1; i <= readings.length; i++) {
      // 5 dakikadan uzun boşlukta alan bölünür.
      if (i < readings.length && readings[i].timeMs - readings[i - 1].timeMs <= 5 * 60000) {
        continue;
      }
      if (i - first > 1) {
        final path = Path()..moveTo(x(readings[first].timeMs), height);
        for (var j = first; j < i; j++) {
          path.lineTo(x(readings[j].timeMs), y(readings[j].mgdl));
        }
        path
          ..lineTo(x(readings[i - 1].timeMs), height)
          ..close();
        canvas.drawPath(path, fill);
      }
      first = i;
    }
  }

  /// Gece Mavisi: son ölçümde dikey çizgi, nokta ve değer.
  void _latestMarker(Canvas canvas, double Function(int) x, double Function(double) y,
      double width, double height) {
    if (readings.isEmpty || selectedMs != null) return;
    final last = readings.last;
    final at = Offset(x(last.timeMs), y(last.mgdl));
    canvas.drawLine(Offset(at.dx, at.dy), Offset(at.dx, height),
        Paint()..color = midnightBlue..strokeWidth = 1.5);
    canvas.drawCircle(at, 10, Paint()..color = midnightBlue.withAlpha(70));
    canvas.drawCircle(at, 6, Paint()..color = midnightBlue);
    final lx = at.dx.clamp(22.0, math.max(22.0, width - 22.0)).toDouble();
    _text(canvas, settings.format(last), Offset(lx, at.dy - 22),
        center: true, color: Colors.white, size: 16);
  }

  /// Parmak ölçümleri kırmızı nokta, insülin dozları alttaki iğne işareti.
  void _entries(Canvas canvas, double Function(int) x, double Function(double) y,
      double height, int span) {
    final from = start.millisecondsSinceEpoch;
    bool visible(int ms) => ms >= from && ms <= from + span;

    for (final p in fingersticks) {
      if (!visible(p.timeMs)) continue;
      final at = Offset(x(p.timeMs), y(p.y));
      canvas.drawCircle(at, 7, Paint()..color = scheme.onSurface);
      canvas.drawCircle(at, 5, Paint()..color = colorLow);
      _text(canvas, settings.formatMgdl(p.y), Offset(at.dx, at.dy - 16),
          center: true, color: scheme.onSurface, size: 12);
    }

    var lastX = -100.0;
    var level = 0;
    for (final d in doses) {
      if (!visible(d.timeMs)) continue;
      final px = x(d.timeMs);
      // Üst üste binmesin diye yakın dozları yukarı kaydır.
      level = px - lastX < 34 ? (level + 1) % 4 : 0;
      lastX = px;
      final color = d.kind == 2 ? const Color(0xFF4DB6AC) : const Color(0xFFB388FF);
      final base = height - 4 - level * 30;
      canvas.drawLine(Offset(px, 0), Offset(px, base),
          Paint()..color = color.withAlpha(60)..strokeWidth = 1);
      canvas.drawPath(
        Path()
          ..moveTo(px, base - 11)
          ..lineTo(px - 6, base)
          ..lineTo(px + 6, base)
          ..close(),
        Paint()..color = color,
      );
      _text(canvas, d.label, Offset(px, base - 19), center: true, color: color, size: 12);
    }
  }

  /// Eğimin giderek söndüğünü varsayan kaba tahmin ve belirsizlik konisi.
  void _prediction(Canvas canvas, double Function(int) x, double Function(double) y, int span) {
    final v = velocity;
    if (v == null || readings.isEmpty) return;
    final last = readings.last;
    final horizon = math.min(30.0, (start.millisecondsSinceEpoch + span - last.timeMs) / 60000);
    if (horizon < 3) return;
    final mid = <Offset>[], upper = <Offset>[], lower = <Offset>[];
    for (var i = 0; i <= 15; i++) {
      final t = horizon * i / 15;
      final value = (last.mgdl + v * 20 * (1 - math.exp(-t / 20))).clamp(40.0, 400.0).toDouble();
      final spread = 30 * (1 - math.exp(-t / 15));
      final px = x(last.timeMs + (t * 60000).round());
      mid.add(Offset(px, y(value)));
      upper.add(Offset(px, y(value + spread)));
      lower.add(Offset(px, y(value - spread)));
    }
    canvas.drawPath(
      Path()..addPolygon([...upper, ...lower.reversed], true),
      Paint()..color = scheme.primary.withAlpha(30),
    );
    final dash = Paint()
      ..color = scheme.onSurfaceVariant.withAlpha(170)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i + 1 < mid.length; i++) {
      canvas.drawLine(mid[i], Offset.lerp(mid[i], mid[i + 1], 0.55)!, dash);
    }
  }

  // Birim ve tema da değişebildiği için her seferinde yeniden çiz.
  @override
  bool shouldRepaint(_ChartPainter old) => true;
}

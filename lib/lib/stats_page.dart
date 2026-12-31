import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'algorithm.dart';
import 'calibration.dart';
import 'chart.dart';
import 'entry_sheet.dart';
import 'insulin.dart';
import 'midnight.dart';
import 'sensor_service.dart';
import 'l10n.dart';
import 'store.dart';

const _veryLowColor = Color(0xFFB03A3A);
const _veryHighColor = Color(0xFFE08A3C);

class _Day {
  final DateTime date;
  int count = 0, inRange = 0;
  double sum = 0, rapid = 0, long = 0;
  _Day(this.date);
}

class _Stats {
  int count = 0, lowEpisodes = 0;
  double mean = 0, sd = 0, min = 0, max = 0, coverage = 0;
  final bands = List<int>.filled(5, 0); // çok düşük, düşük, hedefte, yüksek, çok yüksek
  /// Saat başına %10, %25, %50, %75, %90 değerleri; veri yoksa null.
  final profile = List<List<double>?>.filled(24, null);
  final days = <_Day>[];

  static _Stats compute(int period) {
    final s = AppSettings.instance;
    final now = DateTime.now();
    final from = DateTime(now.year, now.month, now.day - (period - 1));
    final list = ReadingStore.instance.between(from, now);
    final out = _Stats()..count = list.length;
    if (list.isEmpty) return out;

    final byHour = List.generate(24, (_) => <double>[]);
    final byDay = <DateTime, _Day>{};
    _Day day(DateTime t) {
      final d = DateTime(t.year, t.month, t.day);
      return byDay.putIfAbsent(d, () => _Day(d));
    }

    var sum = 0.0, sumSq = 0.0;
    var lastMinute = -1, minutes = 0;
    int? lowStart, lowLast;
    var counted = false;
    out.min = double.infinity;
    for (final r in list) {
      final v = r.mgdl.toDouble();
      sum += v;
      sumSq += v * v;
      out.min = math.min(out.min, v);
      out.max = math.max(out.max, v);
      final band = v < 54
          ? 0
          : v < s.targetLow
              ? 1
              : v <= s.targetHigh
                  ? 2
                  : v <= 250
                      ? 3
                      : 4;
      out.bands[band]++;
      final t = r.time;
      byHour[t.hour].add(v);
      final d = day(t)
        ..count += 1
        ..sum += v;
      if (band == 2) d.inRange++;

      final minute = r.timeMs ~/ 60000;
      if (minute != lastMinute) minutes++;
      lastMinute = minute;

      // Düşük atağı: hedefin altında en az 15 dakika.
      if (v < s.targetLow) {
        if (lowStart == null || r.timeMs - lowLast! > 5 * 60000) {
          lowStart = r.timeMs;
          counted = false;
        }
        lowLast = r.timeMs;
        if (!counted && r.timeMs - lowStart >= 15 * 60000) {
          out.lowEpisodes++;
          counted = true;
        }
      } else {
        lowStart = null;
      }
    }
    out.mean = sum / list.length;
    out.sd = math.sqrt(math.max(0.0, sumSq / list.length - out.mean * out.mean));
    final expected = math.max(1, now.difference(from).inMinutes);
    out.coverage = math.min(1.0, minutes / expected);

    for (var h = 0; h < 24; h++) {
      final values = byHour[h]..sort();
      if (values.length < 5) continue;
      double at(double p) => values[((values.length - 1) * p).round()];
      out.profile[h] = [at(0.1), at(0.25), at(0.5), at(0.75), at(0.9)];
    }

    for (final dose in Insulin.instance.doses) {
      if (dose.time.isBefore(from)) continue;
      final d = day(dose.time);
      if (dose.kind == 2) {
        d.long += dose.units;
      } else {
        d.rapid += dose.units;
      }
    }
    out.days.addAll(byDay.values.toList()..sort((a, b) => b.date.compareTo(a.date)));
    return out;
  }
}

class StatsPage extends StatefulWidget {
  /// Sekme görünmüyorken hesap yapılmaz.
  final bool active;
  const StatsPage({super.key, required this.active});
  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  static Map<int, String> get periods => {1: tr('Bugün'), 7: tr('7 gün'), 14: tr('14 gün'), 30: tr('30 gün'), 90: tr('90 gün')};

  late final Listenable _changes = Listenable.merge(
      [AppSettings.instance, Calibrations.instance, Algorithm.instance, Insulin.instance]);
  int period = 14;
  _Stats? _cache;
  String _cacheKey = '';

  void _invalidate() => setState(() => _cache = null);

  @override
  void initState() {
    super.initState();
    _changes.addListener(_invalidate);
    SensorService.instance.addListener(_onSensor);
  }

  @override
  void dispose() {
    _changes.removeListener(_invalidate);
    SensorService.instance.removeListener(_onSensor);
    super.dispose();
  }

  void _onSensor() {
    if (widget.active) setState(() {});
  }

  _Stats _stats() {
    final key = '$period-${SensorService.instance.latest?.timeMs}-${DateTime.now().day}';
    if (_cache == null || key != _cacheKey) {
      _cacheKey = key;
      _cache = _Stats.compute(period);
    }
    return _cache!;
  }

  String _units(double v) => v == v.roundToDouble()
      ? v.round().toString()
      : v.toStringAsFixed(1).replaceAll('.', ',');

  Widget _card(String title, Widget child) => Card(
        margin: const EdgeInsets.only(bottom: 10),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            child,
          ]),
        ),
      );

  Widget _ranges(_Stats st) {
    final s = AppSettings.instance;
    final low = s.formatMgdl(s.targetLow.toDouble());
    final high = s.formatMgdl(s.targetHigh.toDouble());
    final m = s.midnight;
    final rows = [
      (4, trf('Çok yüksek (>{0})', [s.formatMgdl(250)]), m ? midnightVeryHigh : _veryHighColor),
      (3, trf('Yüksek (>{0})', [high]), m ? midnightHigh : colorHigh),
      (2, trf('Hedefte ({0}-{1})', [low, high]), m ? midnightGood : colorGood),
      (1, trf('Düşük (<{0})', [low]), m ? midnightLow : colorLow),
      (0, trf('Çok düşük (<{0})', [s.formatMgdl(54)]), m ? midnightVeryLow : _veryLowColor),
    ];
    return Column(children: [
      for (final (i, label, color) in rows)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Expanded(flex: 5, child: Text(label, style: const TextStyle(fontSize: 13))),
            Expanded(
              flex: 4,
              child: LinearProgressIndicator(
                value: st.bands[i] / st.count,
                color: color,
                minHeight: 10,
                borderRadius: BorderRadius.circular(5),
              ),
            ),
            SizedBox(
              width: 54,
              child: Text('${(st.bands[i] * 100 / st.count).toStringAsFixed(st.bands[i] * 100 < st.count * 10 ? 1 : 0).replaceAll('.', ',')}%',
                  textAlign: TextAlign.right),
            ),
          ]),
        ),
    ]);
  }

  Widget _summary(_Stats st) {
    final s = AppSettings.instance;
    final cv = st.mean > 0 ? st.sd * 100 / st.mean : 0.0;
    Widget item(String title, String value, [Color? color]) => SizedBox(
          width: 100,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontSize: 12)),
            Text(value, style: TextStyle(fontSize: 21, color: color)),
          ]),
        );
    return Wrap(spacing: 8, runSpacing: 12, children: [
      item(tr('Ortalama'), s.formatMgdl(st.mean)),
      item('A1C (GMI)',
          '${(3.31 + 0.02392 * st.mean).toStringAsFixed(1).replaceAll('.', ',')}%'),
      item(tr('Sapma (SD)'), s.formatMgdl(st.sd)),
      item(tr('Değişkenlik'), '${cv.round()}%', cv <= 36 ? colorGood : colorHigh),
      item(tr('En düşük'), s.formatMgdl(st.min)),
      item(tr('En yüksek'), s.formatMgdl(st.max)),
      item(tr('Düşük atağı'), '${st.lowEpisodes}', st.lowEpisodes == 0 ? colorGood : colorLow),
      item(tr('Veri'), '${(st.coverage * 100).round()}%'),
    ]);
  }

  /// Gece Mavisi: hücreli özet tablosu.
  Widget _midnightSummary(_Stats st) {
    final s = AppSettings.instance;
    final cv = st.mean > 0 ? st.sd * 100 / st.mean : 0.0;
    Widget cell(String title, String value, {String unit = '', Color? color}) => Container(
          color: color?.withAlpha(30),
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, color: midnightMuted)),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text.rich(TextSpan(children: [
                TextSpan(
                    text: value,
                    style: TextStyle(
                        fontSize: 24, fontWeight: FontWeight.w700, color: color)),
                if (unit.isNotEmpty)
                  TextSpan(
                      text: ' $unit',
                      style: const TextStyle(fontSize: 11, color: midnightMuted)),
              ])),
            ),
          ]),
        );
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Expanded(
              child: Text(tr('Özet'),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ),
            Text(periods[period]!, style: const TextStyle(color: midnightMuted)),
          ]),
        ),
        const Divider(height: 1),
        Table(
          border: TableBorder.symmetric(inside: const BorderSide(color: midnightLine)),
          children: [
            TableRow(children: [
              cell(tr('Ortalama'), s.formatMgdl(st.mean), unit: s.unit),
              cell('A1C (GMI)',
                  '${(3.31 + 0.02392 * st.mean).toStringAsFixed(1).replaceAll('.', ',')}%'),
              cell(tr('Sapma (SD)'), s.formatMgdl(st.sd)),
            ]),
            TableRow(children: [
              cell(tr('Değişkenlik'), '${cv.round()}%',
                  color: cv <= 36 ? midnightGood : midnightHigh),
              cell(tr('En düşük'), s.formatMgdl(st.min), unit: s.unit),
              cell(tr('En yüksek'), s.formatMgdl(st.max), unit: s.unit),
            ]),
            TableRow(children: [
              cell(tr('Düşük atağı'), '${st.lowEpisodes}'),
              cell(tr('Veri'), '${(st.coverage * 100).round()}%'),
              const SizedBox.shrink(),
            ]),
          ],
        ),
      ]),
    );
  }

  Widget _days(_Stats st) {
    final s = AppSettings.instance;
    return Column(children: [
      for (final d in st.days)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            SizedBox(width: 48, child: Text('${d.date.day}.${d.date.month}')),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(d.count == 0
                    ? tr('Şeker verisi yok')
                    : trf('Hedefte {0}% • Ort. {1}', [(d.inRange * 100 / d.count).round(), s.formatMgdl(d.sum / d.count)])),
                if (d.rapid > 0 || d.long > 0)
                  Text(trf('İnsülin: hızlı {0} Ü, uzun {1} Ü', [_units(d.rapid), _units(d.long)]),
                      style: const TextStyle(fontSize: 12)),
              ]),
            ),
          ]),
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active) return const SizedBox.shrink();
    final st = _stats();
    final scheme = Theme.of(context).colorScheme;
    final midnight = AppSettings.instance.midnight;
    return ListView(padding: const EdgeInsets.all(12), children: [
      if (midnight) ...[
        MidnightHeader(
            connected: SensorService.instance.link == LinkState.connected,
            subtitle: '${tr('İstatistikler')} • Sibionics',
            onAdd: () => showEntrySheet(context)),
        MidnightSegments([
          for (final e in periods.entries)
            (Text(e.value), period == e.key, () => setState(() => period = e.key)),
        ]),
      ] else
        Wrap(spacing: 6, children: [
          for (final e in periods.entries)
            ChoiceChip(
              label: Text(e.value),
              selected: period == e.key,
              onSelected: (_) => setState(() => period = e.key),
            ),
        ]),
      const SizedBox(height: 10),
      if (st.count == 0)
        Padding(
          padding: EdgeInsets.all(40),
          child: Center(child: Text(tr('Bu dönemde veri yok'))),
        )
      else ...[
        _card(tr('Aralıkta kalma (TIR)'), _ranges(st)),
        if (midnight) _midnightSummary(st) else _card(tr('Özet'), _summary(st)),
        _card(
          tr('Günün saatlerine göre'),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              height: 220,
              child: CustomPaint(
                size: const Size(double.infinity, 220),
                painter: _ProfilePainter(st.profile, scheme),
              ),
            ),
            Text(
                tr('Çizgi: ortanca. Koyu alan: ölçümlerin ortadaki %50\'si. Açık alan: %80\'i.'),
                style: TextStyle(fontSize: 12)),
          ]),
        ),
        _card(tr('Günler'), _days(st)),
        Text(
            tr('GMI tahmini bir değerdir, en az 14 günlük veriyle anlamlıdır; laboratuvar HbA1c yerine geçmez.'),
            style: TextStyle(fontSize: 12)),
      ],
    ]);
  }
}

class _ProfilePainter extends CustomPainter {
  final List<List<double>?> profile;
  final ColorScheme scheme;
  _ProfilePainter(this.profile, this.scheme);

  @override
  void paint(Canvas canvas, Size size) {
    final s = AppSettings.instance;
    const left = 34.0, bottom = 18.0;
    final height = size.height - bottom;
    var top = 250.0;
    for (final p in profile) {
      if (p != null) top = math.max(top, p[4] + 20);
    }
    double x(int h) => left + (h + 0.5) / 24 * (size.width - left);
    double y(double v) => height - v / top * height;

    void text(String t, Offset at) {
      final tp = TextPainter(
        text: TextSpan(
            text: t, style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(at.dx, at.dy - tp.height / 2));
    }

    canvas.drawRect(
      Rect.fromLTRB(left, y(s.targetHigh.toDouble()), size.width, y(s.targetLow.toDouble())),
      Paint()..color = colorGood.withAlpha(35),
    );
    final grid = Paint()..color = scheme.outlineVariant.withAlpha(90);
    for (final v in [50.0, 100.0, 150.0, 200.0, 250.0, 300.0, 350.0]) {
      if (v > top) break;
      canvas.drawLine(Offset(left, y(v)), Offset(size.width, y(v)), grid);
      text(s.formatMgdl(v), Offset(0, y(v)));
    }
    for (var h = 0; h < 24; h += 6) {
      text('${h.toString().padLeft(2, '0')}:00', Offset(x(h) - 8, height + 10));
    }

    // Veri olmayan saatlerde çizim bölünür.
    var h = 0;
    while (h < 24) {
      if (profile[h] == null) {
        h++;
        continue;
      }
      var end = h;
      while (end + 1 < 24 && profile[end + 1] != null) {
        end++;
      }
      void band(int lo, int hi, int alpha) {
        final points = [
          for (var i = h; i <= end; i++) Offset(x(i), y(profile[i]![hi])),
          for (var i = end; i >= h; i--) Offset(x(i), y(profile[i]![lo])),
        ];
        canvas.drawPath(Path()..addPolygon(points, true),
            Paint()..color = scheme.primary.withAlpha(alpha));
      }

      band(0, 4, 40);
      band(1, 3, 80);
      final line = Paint()
        ..color = scheme.primary
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round;
      for (var i = h; i < end; i++) {
        canvas.drawLine(Offset(x(i), y(profile[i]![2])), Offset(x(i + 1), y(profile[i + 1]![2])), line);
      }
      if (h == end) canvas.drawCircle(Offset(x(h), y(profile[h]![2])), 3, line);
      h = end + 1;
    }
  }

  @override
  bool shouldRepaint(_ProfilePainter old) => true;
}

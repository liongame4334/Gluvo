import 'dart:math' as math;

import 'smoothing.dart';
import 'store.dart';

/// Eğim, gürültü ve delta. Hesap JugglucoNG'nin TrendEngine'inden uyarlandı.
class Trend {
  final double? velocity; // mg/dL / dakika
  final double? noise; // eğriden sapmanın karesi ortalaması
  final double? delta; // son ~5 dakikadaki değişim, mg/dL
  const Trend({this.velocity, this.noise, this.delta});

  /// Ok açısı (derece, saat yönü). Yatay = 0, hızlı yükseliş = -90.
  double get angle => -((velocity ?? 0) / 2).clamp(-1.0, 1.0) * 90;

  static Trend of(Reading? latest) {
    if (latest == null) return const Trend();
    final since = latest.time.subtract(const Duration(minutes: 25));
    final raw = ReadingStore.instance.between(since, latest.time).reversed.toList();
    final settings = AppSettings.instance;
    // en yeni başta
    final shown = settings.smoothMode != 0 && settings.smoothCurrent
        ? Smoothing.range(since, latest.time, true).reversed.toList()
        : raw;
    final t = from(shown);
    // Gürültü göstergesi her zaman yumuşatılmamış veriden hesaplanır.
    return Trend(velocity: t.velocity, delta: t.delta, noise: from(raw).noise);
  }

  /// [list] en yeni ölçüm başta olacak şekilde sıralı olmalı.
  static Trend from(List<Reading> list) {
    if (list.length < 2) return const Trend();

    final gaps = <double>[];
    for (var i = 0; i + 1 < list.length && gaps.length < 12; i++) {
      final g = (list[i].timeMs - list[i + 1].timeMs) / 60000;
      if (g > 0) gaps.add(g);
    }
    gaps.sort();
    final cadence = gaps.isEmpty ? 5.0 : gaps[gaps.length ~/ 2];
    final window =
        (20 * math.pow(cadence / 5, 1 / 3)).clamp(8.0, 25.0).toDouble() * 60000;
    final newest = list.first.timeMs;
    final pts = list.takeWhile((r) => newest - r.timeMs <= window).take(30).toList();

    double? delta;
    for (final r in list) {
      final age = (newest - r.timeMs) / 60000;
      if (age >= 4.5) {
        if (age <= 7) delta = list.first.mgdl - r.mgdl;
        break;
      }
    }
    if (pts.length < 2) return Trend(delta: delta);

    // Yeni ölçümlere daha çok ağırlık veren doğrusal eğim.
    final tau = 5 * cadence;
    var sw = 0.0, sx = 0.0, sy = 0.0, sxy = 0.0, sxx = 0.0;
    for (final r in pts) {
      final x = (r.timeMs - newest) / 60000;
      final w = math.exp(x / tau);
      sw += w;
      sx += w * x;
      sy += w * r.mgdl;
      sxy += w * x * r.mgdl;
      sxx += w * x * x;
    }
    final den = sw * sxx - sx * sx;
    final velocity = den <= 1e-6 ? null : (sw * sxy - sx * sy) / den;
    return Trend(velocity: velocity, noise: _noise(pts), delta: delta);
  }

  /// İkinci derece eğri uydurup kalan hatayı döndürür.
  static double? _noise(List<Reading> pts) {
    final n = pts.length;
    final span = pts.first.timeMs - pts.last.timeMs;
    if (n < 4 || span <= 0) return null;
    final scale = (n - 1) / span;
    final x = [for (final r in pts) (r.timeMs - pts.first.timeMs) * scale];
    var sx = 0.0, sx2 = 0.0, sx3 = 0.0, sx4 = 0.0, sy = 0.0, sxy = 0.0, sx2y = 0.0;
    for (var i = 0; i < n; i++) {
      final a = x[i], y = pts[i].mgdl.toDouble(), a2 = a * a;
      sx += a;
      sx2 += a2;
      sx3 += a2 * a;
      sx4 += a2 * a2;
      sy += y;
      sxy += a * y;
      sx2y += a2 * y;
    }
    final det = n * (sx2 * sx4 - sx3 * sx3) -
        sx * (sx * sx4 - sx3 * sx2) +
        sx2 * (sx * sx3 - sx2 * sx2);
    if (det == 0) return null;
    final a = (sy * (sx2 * sx4 - sx3 * sx3) -
            sx * (sxy * sx4 - sx3 * sx2y) +
            sx2 * (sxy * sx3 - sx2y * sx2)) /
        det;
    final b = (n * (sxy * sx4 - sx3 * sx2y) -
            sy * (sx * sx4 - sx3 * sx2) +
            sx2 * (sx * sx2y - sxy * sx2)) /
        det;
    final c = (n * (sx2 * sx2y - sxy * sx3) -
            sx * (sx * sx2y - sxy * sx2) +
            sy * (sx * sx3 - sx2 * sx2)) /
        det;
    var sum = 0.0;
    for (var i = 0; i < n; i++) {
      final e = pts[i].mgdl - (a + b * x[i] + c * x[i] * x[i]);
      sum += e * e;
    }
    return sum / n;
  }
}

import 'dart:math' as math;

import 'store.dart';

/// Veri yumuşatma. JugglucoNG'nin GlucoseSmoothing (ortalama penceresi) ve
/// CausalGlucoseFilter (Kalman) kodlarından uyarlandı (GPL-3).
/// Kayıtlı veri değişmez; sadece gösterilen ve gönderilen değer yumuşar.
class Smoothing {
  static const off = 0, kalman = 1, average = 2;
  static const windows = [2, 3, 4, 5, 7, 10, 13];
  static const _gapMs = 15 * 60000;
  static const _historyMs = 60 * 60000;

  /// [from]-[to] aralığı; [enabled] ise yumuşatılmış.
  static List<Reading> range(DateTime from, DateTime to, bool enabled) {
    final store = ReadingStore.instance;
    final s = AppSettings.instance;
    if (!enabled || s.smoothMode == off) return store.between(from, to);
    // Filtrenin ısınması için biraz daha eskiden başla.
    final all = store.between(from.subtract(const Duration(milliseconds: _historyMs)), to);
    final out = s.smoothMode == kalman
        ? _kalman(all)
        : _average(all, s.smoothMinutes * 30000);
    final start = from.millisecondsSinceEpoch;
    return [
      for (final r in out)
        if (r.timeMs >= start) r
    ];
  }

  /// Ekrandaki, alarmlardaki ve kilit ekranındaki güncel değer.
  static Reading? current(Reading? latest) {
    final s = AppSettings.instance;
    if (latest == null || s.smoothMode == off || !s.smoothCurrent) return latest;
    final list = range(latest.time, latest.time, true);
    return list.isEmpty ? latest : list.last;
  }

  static Reading _with(Reading r, double mgdl) =>
      Reading(r.index, r.timeMs, mgdl / 18.0182, mgdl, r.tempC);

  /// Sadece geçmişe bakan seviye + eğim filtresi.
  static List<Reading> _kalman(List<Reading> list) {
    final out = <Reading>[];
    var windowStart = 0;
    for (var at = 0; at < list.length; at++) {
      while (list[windowStart].timeMs <= list[at].timeMs - _historyMs) {
        windowStart++;
      }
      out.add(_with(list[at], _estimate(list, windowStart, at)));
    }
    return out;
  }

  static double _estimate(List<Reading> list, int start, int at) {
    const qGlucose = 1.0, qRate = 0.35, r = 25.0, rMax = 400.0, chi = 15.13;
    var g = 0.0, rate = 0.0, p00 = 0.0, p01 = 0.0, p11 = 0.0;
    int? last;
    for (var i = start; i <= at; i++) {
      final z = list[i].mgdl.toDouble();
      final t = list[i].timeMs;
      if (last == null || t - last > _gapMs) {
        g = z;
        rate = 0;
        p00 = r;
        p01 = 0;
        p11 = 4;
        last = t;
        continue;
      }
      if (t <= last) continue;
      final dt = (t - last) / 60000;
      last = t;

      final d = math.exp(-dt / 30);
      final gPred = g + rate * dt;
      final ratePred = rate * d;
      final a00 = p00 + 2 * dt * p01 + dt * dt * p11 + qGlucose * dt / 5;
      final a01 = d * (p01 + dt * p11);
      final a11 = d * d * p11 + qRate * dt / 5;

      // Beklenmedik sıçramanın ağırlığı azaltılır.
      final innovation = z - gPred;
      var v = a00 + r;
      if (innovation * innovation / v > chi) {
        v = a00 + (innovation * innovation / chi - a00).clamp(r, rMax).toDouble();
      }
      final k0 = a00 / v;
      final k1 = a01 / v;
      g = gPred + k0 * innovation;
      rate = (ratePred + k1 * innovation).clamp(-4.0, 4.0).toDouble();
      p00 = math.max(a00 - k0 * k0 * v, 0.1);
      p01 = a01 - k0 * k1 * v;
      p11 = math.max(a11 - k1 * k1 * v, 0.001);
    }
    return g;
  }

  /// Ortalı pencere; veri parçasının uçlarında doğrusal uydurma (gecikme olmasın).
  static List<Reading> _average(List<Reading> list, int half) {
    final out = <Reading>[];
    var segment = <Reading>[];
    void flush() {
      var a = 0, b = 0;
      for (final p in segment) {
        final min = p.timeMs - half, max = p.timeMs + half;
        while (segment[a].timeMs < min) {
          a++;
        }
        while (b < segment.length && segment[b].timeMs <= max) {
          b++;
        }
        var n = 0;
        var sx = 0.0, sy = 0.0, sxx = 0.0, sxy = 0.0;
        var low = double.infinity, high = -double.infinity;
        for (var i = a; i < b; i++) {
          final x = (segment[i].timeMs - p.timeMs) / 60000;
          final y = segment[i].mgdl.toDouble();
          n++;
          sx += x;
          sy += y;
          sxx += x * x;
          sxy += x * y;
          low = math.min(low, y);
          high = math.max(high, y);
        }
        var value = sy / n;
        final clipped = min < segment.first.timeMs || max > segment.last.timeMs;
        final den = n * sxx - sx * sx;
        if (clipped && n >= 2 && den > 1e-12) {
          final slope = (n * sxy - sx * sy) / den;
          value = ((sy - slope * sx) / n).clamp(low, high).toDouble();
        }
        out.add(_with(p, value));
      }
    }

    for (final r in list) {
      if (segment.isNotEmpty && r.timeMs - segment.last.timeMs > _gapMs) {
        flush();
        segment = <Reading>[];
      }
      segment.add(r);
    }
    flush();
    return out;
  }
}

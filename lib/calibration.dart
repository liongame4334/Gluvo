import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'algorithm.dart';
import 'store.dart';

/// Bir parmaktan ölçüm: x = o andaki sensör ham değeri, y = ölçüm (mg/dL).
class CalPoint {
  final int timeMs;
  final double x;
  final double y;
  const CalPoint(this.timeMs, this.x, this.y);
}

/// JugglucoNG CalibrationMath.kt'nin varsayılan yöntemi (sane_weighted_ols,
/// "fresh" ağırlık). Kalibrasyon sadece girildiği andan sonrasını etkiler.
/// JugglucoNG GPL-3 lisanslıdır.
class Calibrations extends ChangeNotifier {
  Calibrations._();
  static final Calibrations instance = Calibrations._();

  static const _hourMs = 3600000.0;
  final Map<String, List<CalPoint>> _cache = {};

  /// Ham ve algoritma kalibrasyonları ayrı tutulur, karışmaz.
  String _storageKey(String key) =>
      Algorithm.instance.active ? '${key}_orig' : key;

  /// [key]: ReadingStore.keyFor(sensorId)
  List<CalPoint> of(String key) => _load(_storageKey(key));

  List<CalPoint> _load(String key) => _cache.putIfAbsent(key, () {
        final raw = AppSettings.instance.prefs.getString('cal_$key');
        if (raw == null) return <CalPoint>[];
        return [
          for (final p in jsonDecode(raw) as List)
            CalPoint((p[0] as num).toInt(), (p[1] as num).toDouble(),
                (p[2] as num).toDouble()),
        ];
      });

  Future<void> add(String key, CalPoint point) async {
    final list = of(key)..removeWhere((p) => p.timeMs == point.timeMs);
    list
      ..add(point)
      ..sort((a, b) => a.timeMs.compareTo(b.timeMs));
    await _save(key);
  }

  Future<void> remove(String key, CalPoint point) async {
    of(key).remove(point);
    await _save(key);
  }

  Future<void> _save(String key) async {
    await AppSettings.instance.prefs.setString('cal_${_storageKey(key)}',
        jsonEncode([for (final p in of(key)) [p.timeMs, p.x, p.y]]));
    notifyListeners();
  }

  Reading apply(String key, Reading r) {
    final v = value(key, r.mgdl, r.timeMs);
    if (v == r.mgdl) return r;
    return Reading(r.index, r.timeMs, v / 18.0182, v, r.tempC);
  }

  double value(String key, double raw, int timeMs) {
    if (raw <= 0) return raw;
    final points = [
      for (final p in of(key))
        if (p.timeMs <= timeMs) p
    ];
    if (points.isEmpty) return raw;
    // Tek nokta: sabit fark.
    final result = points.length == 1
        ? raw + points.first.y - points.first.x
        : _weightedOls(raw, timeMs, points);
    return result.isFinite ? result.clamp(1.0, 1000.0).toDouble() : raw;
  }

  double _weightedOls(double target, int timeMs, List<CalPoint> points) {
    final newest = points.last.timeMs;
    final weights = [
      for (final p in points)
        math.pow(0.5, (timeMs - p.timeMs) / _hourMs / (18.0 * 0.45)).toDouble() *
            (p.timeMs == newest ? 1.25 : 1.0)
    ];

    var sumW = 0.0, sumWX = 0.0, sumWY = 0.0, sumOffset = 0.0, plainOffset = 0.0;
    for (var i = 0; i < points.length; i++) {
      final p = points[i];
      sumW += weights[i];
      sumWX += weights[i] * p.x;
      sumWY += weights[i] * p.y;
      sumOffset += weights[i] * (p.y - p.x);
      plainOffset += p.y - p.x;
    }

    var regression = target +
        (sumW > 1e-9 ? sumOffset / sumW : plainOffset / points.length);
    if (sumW > 1e-9) {
      final meanX = sumWX / sumW;
      final meanY = sumWY / sumW;
      var sxx = 0.0, sxy = 0.0;
      for (var i = 0; i < points.length; i++) {
        final dx = points[i].x - meanX;
        sxx += weights[i] * dx * dx;
        sxy += weights[i] * dx * (points[i].y - meanY);
      }
      if (sxx > 1e-14 * sumW * meanX * meanX) {
        final slope = (sxy / sxx).clamp(0.65, 1.35).toDouble();
        regression = slope * target + meanY - slope * meanX;
      }
    }

    // En yakın ölçüme hafifçe yaklaştır.
    final distances = [for (final p in points) (p.x - target).abs()]..sort();
    final mid = distances.length ~/ 2;
    final median = distances.length.isEven
        ? (distances[mid - 1] + distances[mid]) / 2
        : distances[mid];
    final scale = math.max(median, math.max(target.abs() * 0.02, 1e-9));
    var total = 0.0, weighted = 0.0;
    var minDx = double.infinity, minHours = double.infinity;
    for (final p in points) {
      final dx = (p.x - target).abs() / scale;
      final hours = (p.timeMs - timeMs).abs() / _hourMs;
      final influence = 1 / (1 + dx + hours / 6);
      total += influence;
      weighted += influence * (p.y - p.x);
      minDx = math.min(minDx, dx);
      minHours = math.min(minHours, hours);
    }
    if (total <= 1e-9) return regression;
    final snap = 1 / (1 + minDx * 2.5) * (1 / (1 + minHours / 8)) * 0.25;
    return regression * (1 - snap) + (target + weighted / total) * snap;
  }
}

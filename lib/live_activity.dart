import 'l10n.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'metrics.dart';
import 'sensor_service.dart';
import 'smoothing.dart';
import 'store.dart';

/// iOS kilit ekranındaki canlı şeker göstergesi (Canlı Etkinlik).
class LiveActivity {
  static const _channel = MethodChannel('liveactivity');

  /// Son hata; ayarlar ekranında gösterilir. null = sorun yok.
  static final status = ValueNotifier<String?>(null);
  static bool _busy = false;

  static Future<void> update() async {
    final s = AppSettings.instance;
    if (!s.liveActivity || _busy) return;
    final service = SensorService.instance;
    final latest = Smoothing.current(service.latest);
    if (latest == null) return;
    _busy = true;
    try {
      final from = latest.time.subtract(const Duration(hours: 3));
      final list = Smoothing.range(from, latest.time, s.smoothChart);
      final step = (list.length / 45).ceil().clamp(1, 1000).toInt();
      final xs = <double>[], ys = <double>[];
      // Son ölçüm her zaman listede olsun diye sondan başla.
      for (var i = list.length - 1; i >= 0; i -= step) {
        xs.insert(0, (list[i].timeMs - from.millisecondsSinceEpoch) / (3 * 3600000));
        ys.insert(0, list[i].mgdl.toDouble());
      }
      final trend = Trend.of(latest);
      final d = trend.delta;
      status.value = await _channel.invokeMethod<String>('update', {
        'value': s.format(latest),
        'unit': s.unit,
        'angle': trend.angle,
        'delta': d == null ? '' : '${d >= 0 ? '+' : '-'}${s.formatMgdl(d.abs())}',
        'timeMs': latest.timeMs,
        'level': latest.mgdl < s.targetLow ? -1 : (latest.mgdl > s.targetHigh ? 1 : 0),
        'low': s.targetLow.toDouble(),
        'high': s.targetHigh.toDouble(),
        'xs': xs,
        'ys': ys,
      });
    } catch (e) {
      status.value = trf('Kilit ekranı göstergesi açılamadı: {0}', [e]);
    } finally {
      _busy = false;
    }
  }

  static Future<void> end() async {
    try {
      await _channel.invokeMethod('end');
    } catch (e) {
      debugPrint('Canlı etkinlik kapatılamadı: $e');
    }
  }
}

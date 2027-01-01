import 'l10n.dart';
import 'metrics.dart';
import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'sounds.dart';
import 'store.dart';

/// Bildirim ve alarmlar. Not: iOS'ta sessiz mod / Odak açıkken ses çıkmayabilir.
class Alerts {
  Alerts._();
  static final Alerts instance = Alerts._();

  // Ölçüm bildirimleri 100-109 arasında sırayla numara alır: saat aynı
  // numarayı "güncelleme" sayıp göstermeyebilir.
  static const _idReading = 100, _idLow = 2, _idHigh = 3, _idSignal = 4, _idUnreadable = 5;

  final _plugin = FlutterLocalNotificationsPlugin();
  int _lastReadingMs = 0;
  DateTime? _lastLow, _lastHigh, _lastNotify, _lastUnreadable;

  AppSettings get _s => AppSettings.instance;

  Future<void> init() async {
    await _plugin.initialize(const InitializationSettings(
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    ));
    await AlarmSounds.install();
  }

  /// İzin yoksa iOS sorar. Verilmediyse false.
  Future<bool> requestPermission() async {
    final ok = await _plugin
        .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
        ?.requestPermissions(alert: true, badge: true, sound: true);
    return ok ?? false;
  }

  NotificationDetails _details(bool sound, [String tone = 'default']) =>
      NotificationDetails(
        iOS: DarwinNotificationDetails(
          sound: sound ? AlarmSounds.fileFor(tone) : null,
          presentAlert: true,
          presentBanner: true,
          presentList: true,
          presentSound: sound,
        ),
      );

  Future<void> show(int id, String title, String body,
      {bool sound = true, String tone = 'default'}) async {
    // Eskisi silinmezse iOS "güncelleme" sayar ve saate yeni bildirim gitmez.
    await _plugin.cancel(id);
    await _plugin.show(id, title, body, _details(sound, tone));
  }

  /// Ölçüm bildirimi: öncekini siler, istenirse bir süre sonra kendini de siler.
  Future<void> _showReading(String title, String body, {bool sound = true}) async {
    final old = _s.prefs.getInt('notify_last_id') ?? _idReading;
    final id = _idReading + (old - _idReading + 1) % 10;
    await _plugin.cancel(old);
    await _s.prefs.setInt('notify_last_id', id);
    await show(id, title, body, sound: sound);
    final seconds = _s.notifyClearSec;
    if (seconds > 0) {
      Timer(Duration(seconds: seconds), () => _plugin.cancel(id));
    }
  }

  /// Seçilen sesi bildirim olarak çalar.
  Future<void> preview(String tone) =>
      show(_idLow, tr('Alarm sesi'), AlarmSounds.names[tone] ?? '', tone: tone);

  Future<void> test() => _showReading('Gluvo', tr('Deneme bildirimi'));

  /// Kalibrasyon/algoritma uygulanmış güncel değer geldiğinde çağrılır.
  Future<void> onReading(Reading r) async {
    final now = DateTime.now();
    // Geçmiş veriler ve tekrarlar bildirim üretmez.
    if (now.difference(r.time).inMinutes >= 3 || r.timeMs <= _lastReadingMs) return;
    _lastReadingMs = r.timeMs;

    // Değerin yanına eğilim oku ve son ~5 dakikadaki fark (delta).
    final value = '${_s.format(r)} ${_s.unit}${_s.notifyTrend ? _trendText(r) : ''}';
    bool due(DateTime? last, int minutes) =>
        last == null || now.difference(last).inSeconds >= minutes * 60 - 20;

    var alarmed = false;
    if (_s.lowAlarm && r.mgdl <= _s.lowLimit) {
      if (due(_lastLow, _s.repeatMinutes)) {
        _lastLow = now;
        alarmed = true;
        await show(_idLow, trf('DÜŞÜK ŞEKER: {0}', [value]), tr('Parmaktan ölçüp kontrol edin.'),
            tone: _s.tone('low'));
      }
    } else {
      _lastLow = null;
    }
    if (_s.highAlarm && r.mgdl >= _s.highLimit) {
      if (due(_lastHigh, _s.repeatMinutes)) {
        _lastHigh = now;
        alarmed = true;
        await show(_idHigh, trf('YÜKSEK ŞEKER: {0}', [value]), tr('Parmaktan ölçüp kontrol edin.'),
            tone: _s.tone('high'));
      }
    } else {
      _lastHigh = null;
    }

    if (_s.notifyEveryReading && !alarmed && due(_lastNotify, _s.notifyMinutes)) {
      _lastNotify = now;
      await _showReading(value, trf('Son ölçüm {0}', [_hm(r.time)]), sound: _s.notifySound);
    }

    await _scheduleSignalLoss(r);
  }

  /// Güncel kayıt geldi ama değeri okunamıyor. Düşük ya da yüksek alarmı
  /// açık olan kullanıcı, alarmın çalışamadığını bilmeli.
  Future<void> onUnreadable(DateTime time) async {
    final now = DateTime.now();
    if (!_s.lowAlarm && !_s.highAlarm) return;
    if (now.difference(time).inMinutes >= 3) return;
    final last = _lastUnreadable;
    if (last != null &&
        now.difference(last).inSeconds < _s.repeatMinutes * 60 - 20) {
      return;
    }
    _lastUnreadable = now;
    await show(_idUnreadable, tr('DEĞER OKUNAMIYOR'),
        tr('Parmaktan ölçüp kontrol edin.'), tone: _s.tone('signal'));
  }

  /// Her veride ileri tarihe kurulur; veri gelmezse iOS kendisi gösterir.
  Future<void> _scheduleSignalLoss(Reading r) async {
    await cancelSignalLoss();
    if (!_s.signalAlarm) return;
    final at = r.time.add(Duration(minutes: _s.signalMinutes));
    if (!at.isAfter(DateTime.now())) return;
    await _plugin.zonedSchedule(
      _idSignal,
      tr('VERİ GELMİYOR'),
      trf('{0} dakikadır sensörden değer alınamadı.', [_s.signalMinutes]),
      tz.TZDateTime.from(at, tz.UTC),
      _details(true, _s.tone('signal')),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  Future<void> cancelSignalLoss() => _plugin.cancel(_idSignal);

  /// Örn. " ↗ +6". Yeterli veri yoksa ilgili parça yazılmaz.
  String _trendText(Reading r) {
    final t = Trend.of(r);
    final v = t.velocity; // mg/dL / dakika
    final d = t.delta;
    final arrow = v == null
        ? ''
        : v >= 2
            ? ' ↑'
            : v >= 1
                ? ' ↗'
                : v > -1
                    ? ' →'
                    : v > -2
                        ? ' ↘'
                        : ' ↓';
    final delta = d == null ? '' : ' ${d >= 0 ? '+' : '-'}${_s.formatMgdl(d.abs())}';
    return '$arrow$delta';
  }

  String _hm(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

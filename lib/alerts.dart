import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'sounds.dart';
import 'store.dart';

/// Bildirim ve alarmlar. Not: iOS'ta sessiz mod / Odak açıkken ses çıkmayabilir.
class Alerts {
  Alerts._();
  static final Alerts instance = Alerts._();

  static const _idReading = 1, _idLow = 2, _idHigh = 3, _idSignal = 4;

  final _plugin = FlutterLocalNotificationsPlugin();
  int _lastReadingMs = 0;
  DateTime? _lastLow, _lastHigh, _lastNotify;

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
          {bool sound = true, String tone = 'default'}) =>
      _plugin.show(id, title, body, _details(sound, tone));

  /// Seçilen sesi bildirim olarak çalar.
  Future<void> preview(String tone) =>
      show(_idLow, 'Alarm sesi', AlarmSounds.names[tone] ?? '', tone: tone);

  Future<void> test() => show(_idReading, 'Juggluco4iOS', 'Deneme bildirimi');

  /// Kalibrasyon/algoritma uygulanmış güncel değer geldiğinde çağrılır.
  Future<void> onReading(Reading r) async {
    final now = DateTime.now();
    // Geçmiş veriler ve tekrarlar bildirim üretmez.
    if (now.difference(r.time).inMinutes >= 3 || r.timeMs <= _lastReadingMs) return;
    _lastReadingMs = r.timeMs;

    final value = '${_s.format(r)} ${_s.unit}';
    bool due(DateTime? last, int minutes) =>
        last == null || now.difference(last).inSeconds >= minutes * 60 - 20;

    var alarmed = false;
    if (_s.lowAlarm && r.mgdl <= _s.lowLimit) {
      if (due(_lastLow, _s.repeatMinutes)) {
        _lastLow = now;
        alarmed = true;
        await show(_idLow, 'DÜŞÜK ŞEKER: $value', 'Parmaktan ölçüp kontrol edin.',
            tone: _s.tone('low'));
      }
    } else {
      _lastLow = null;
    }
    if (_s.highAlarm && r.mgdl >= _s.highLimit) {
      if (due(_lastHigh, _s.repeatMinutes)) {
        _lastHigh = now;
        alarmed = true;
        await show(_idHigh, 'YÜKSEK ŞEKER: $value', 'Parmaktan ölçüp kontrol edin.',
            tone: _s.tone('high'));
      }
    } else {
      _lastHigh = null;
    }

    if (_s.notifyEveryReading && !alarmed && due(_lastNotify, _s.notifyMinutes)) {
      _lastNotify = now;
      await show(_idReading, value, 'Son ölçüm ${_hm(r.time)}', sound: _s.notifySound);
    }

    await _scheduleSignalLoss(r);
  }

  /// Her veride ileri tarihe kurulur; veri gelmezse iOS kendisi gösterir.
  Future<void> _scheduleSignalLoss(Reading r) async {
    await cancelSignalLoss();
    if (!_s.signalAlarm) return;
    final at = r.time.add(Duration(minutes: _s.signalMinutes));
    if (!at.isAfter(DateTime.now())) return;
    await _plugin.zonedSchedule(
      _idSignal,
      'VERİ GELMİYOR',
      '${_s.signalMinutes} dakikadır sensörden değer alınamadı.',
      tz.TZDateTime.from(at, tz.UTC),
      _details(true, _s.tone('signal')),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  Future<void> cancelSignalLoss() => _plugin.cancel(_idSignal);

  String _hm(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

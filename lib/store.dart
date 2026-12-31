import 'dart:collection';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'algorithm.dart';
import 'calibration.dart';

/// Uygulama ayarları. Eski sürümdeki anahtarlar korunuyor (ns_url, mac vb.).
class AppSettings extends ChangeNotifier {
  AppSettings._();
  static final AppSettings instance = AppSettings._();

  late SharedPreferences prefs;
  ThemeMode themeMode = ThemeMode.dark;
  bool useMgdl = true;
  String mac = '';
  String nsUrl = '';
  String nsSecret = '';
  bool nsEnabled = false;
  bool useOriginal = false;
  // JugglucoNG'nin EU sensör için yedek değeri (YMWD016F kodu).
  double sensitivity = 1.58;

  Future<void> load() async {
    prefs = await SharedPreferences.getInstance();
    final theme = prefs.getString('theme') ??
        (prefs.getBool('light_mode') == true ? 'light' : 'dark');
    themeMode = theme == 'light'
        ? ThemeMode.light
        : theme == 'system'
            ? ThemeMode.system
            : ThemeMode.dark;
    colorIndex = (prefs.getInt('color') ?? 0).clamp(0, colors.length - 1);
    targetLow = prefs.getDouble('target_low') ?? 65;
    targetHigh = prefs.getDouble('target_high') ?? 162;
    useMgdl = prefs.getBool('use_mgdl') ?? true;
    mac = prefs.getString('mac') ?? '';
    nsUrl = prefs.getString('ns_url') ?? '';
    nsSecret = prefs.getString('ns_secret') ?? '';
    nsEnabled = prefs.getBool('ns_enabled') ?? false;
    useOriginal = prefs.getBool('use_original') ?? false;
    sensitivity = prefs.getDouble('sensitivity') ?? 1.58;
  }

  String get lang => prefs.getString('lang') ?? 'tr';

  void setLang(String v) {
    prefs.setString('lang', v);
    notifyListeners();
  }

  void setOriginal(bool v) {
    useOriginal = v;
    prefs.setBool('use_original', v);
    notifyListeners();
  }

  void setSensitivity(double v) {
    sensitivity = v;
    prefs.setDouble('sensitivity', v);
    notifyListeners();
  }

  bool get midnight => prefs.getBool('midnight') ?? false;

  static const colors = [
    Colors.teal, Colors.blue, Colors.indigo, Colors.purple,
    Colors.pink, Colors.orange, Colors.green,
  ];
  int colorIndex = 0;

  // Gece Mavisi'nin rengi ayrı saklanır; varsayılanı mavi.
  int get midnightColorIndex =>
      (prefs.getInt('midnight_color') ?? 1).clamp(0, colors.length - 1);

  void setTheme(ThemeMode v) {
    themeMode = v;
    prefs.setString('theme', v.name);
    notifyListeners();
  }

  void setColor(int i) {
    colorIndex = i;
    prefs.setInt('color', i);
    notifyListeners();
  }

  void setTargets(double low, double high) {
    targetLow = low;
    targetHigh = high;
    prefs.setDouble('target_low', low);
    prefs.setDouble('target_high', high);
    notifyListeners();
  }

  // Alarm ve bildirim ayarları (hepsi başlangıçta kapalı).
  bool get lowAlarm => prefs.getBool('low_alarm') ?? false;
  bool get highAlarm => prefs.getBool('high_alarm') ?? false;
  bool get signalAlarm => prefs.getBool('signal_alarm') ?? false;
  bool get notifyEveryReading => prefs.getBool('notify_reading') ?? false;
  bool get notifySound => prefs.getBool('notify_sound') ?? false;
  bool get notifyTrend => prefs.getBool('notify_trend') ?? true;
  double get lowLimit => (prefs.getInt('low_limit') ?? 70).toDouble();
  double get highLimit => (prefs.getInt('high_limit') ?? 250).toDouble();
  int get repeatMinutes => prefs.getInt('repeat_min') ?? 15;
  int get signalMinutes => prefs.getInt('signal_min') ?? 20;
  int get notifyMinutes => prefs.getInt('notify_min') ?? 1;

  /// [alarm]: low, high veya signal.
  String tone(String alarm) =>
      prefs.getString('tone_$alarm') ??
      const {'low': 'siren', 'high': 'bip', 'signal': 'can'}[alarm]!;

  void setTone(String alarm, String v) {
    prefs.setString('tone_$alarm', v);
    notifyListeners();
  }

  bool get liveActivity => prefs.getBool('live_activity') ?? true;
  bool get showPrediction => prefs.getBool('show_prediction') ?? true;

  /// Ölçüm bildirimi kaç saniye sonra silinsin; 0 = silme.
  int get notifyClearSec => prefs.getInt('notify_clear_sec') ?? 5;
  int get smoothMode => prefs.getInt('smooth_mode') ?? 0;
  int get smoothMinutes => prefs.getInt('smooth_minutes') ?? 5;
  bool get smoothChart => prefs.getBool('smooth_chart') ?? true;
  bool get smoothCurrent => prefs.getBool('smooth_current') ?? true;
  bool get smoothSent => prefs.getBool('smooth_sent') ?? true;

  void setBool(String key, bool v) {
    prefs.setBool(key, v);
    notifyListeners();
  }

  void setNumber(String key, num v) {
    prefs.setInt(key, v.round());
    notifyListeners();
  }

  void setMgdl(bool v) {
    useMgdl = v;
    prefs.setBool('use_mgdl', v);
    notifyListeners();
  }

  void setMac(String v) {
    mac = v.trim();
    prefs.setString('mac', mac);
  }

  void setNightscout({String? url, String? secret, bool? enabled}) {
    if (url != null) {
      nsUrl = url.trim();
      prefs.setString('ns_url', nsUrl);
    }
    if (secret != null) {
      nsSecret = secret;
      prefs.setString('ns_secret', secret);
    }
    if (enabled != null) {
      nsEnabled = enabled;
      prefs.setBool('ns_enabled', enabled);
    }
    notifyListeners();
  }

  /// Hedef aralığı (mg/dL).
  double targetLow = 65;
  double targetHigh = 162;

  String formatMgdl(double v) =>
      useMgdl ? v.round().toString() : (v / 18.0182).toStringAsFixed(1);

  String get unit => useMgdl ? 'mg/dL' : 'mmol/L';

  String format(Reading r) =>
      useMgdl ? r.mgdl.round().toString() : r.mmol.toStringAsFixed(1);
}

class Reading {
  final int index;
  final int timeMs;
  final double mmol;
  final double mgdl;
  final double tempC;
  const Reading(this.index, this.timeMs, this.mmol, this.mgdl, this.tempC);

  DateTime get time => DateTime.fromMillisecondsSinceEpoch(timeMs);

  String toCsv() => '$index,$timeMs,$mmol,$mgdl,$tempC';

  static Reading? fromCsv(String line) {
    final p = line.split(',');
    if (p.length != 5) return null;
    final i = int.tryParse(p[0]);
    final t = int.tryParse(p[1]);
    final a = double.tryParse(p[2]);
    final b = double.tryParse(p[3]);
    final c = double.tryParse(p[4]);
    if (i == null || t == null || a == null || b == null || c == null) return null;
    return Reading(i, t, a, b, c);
  }
}

/// Sensör başına bir CSV dosyası; yeni kayıtlar sona eklenir.
class ReadingStore {
  ReadingStore._();
  static final ReadingStore instance = ReadingStore._();

  final Map<String, SplayTreeMap<int, Reading>> _data = {};
  late Directory _dir;
  Future<void> _writes = Future.value();

  static String keyFor(String sensorId) =>
      sensorId.replaceAll(RegExp(r'[^A-Za-z0-9]'), '_');

  Future<void> load() async {
    final docs = await getApplicationDocumentsDirectory();
    _dir = Directory('${docs.path}/readings');
    await _dir.create(recursive: true);
    await for (final f in _dir.list()) {
      if (f is! File || !f.path.endsWith('.csv')) continue;
      final name = f.uri.pathSegments.last;
      final map = _mapFor(name.substring(0, name.length - 4));
      for (final line in await f.readAsLines()) {
        final r = Reading.fromCsv(line);
        if (r != null) map[r.index] = r;
      }
    }
  }

  SplayTreeMap<int, Reading> _mapFor(String key) =>
      _data.putIfAbsent(key, () => SplayTreeMap<int, Reading>());

  Iterable<String> get keys =>
      _data.keys.where((k) => _data[k]!.isNotEmpty);

  /// Sıra numarasına göre artan ham kayıtlar.
  Iterable<Reading> all(String key) => _data[key]?.values ?? const <Reading>[];

  /// Seçili algoritmanın değeri. Henüz hesaplanmadıysa null: ham değer
  /// algoritma değeri gibi gösterilmez.
  Reading? base(String key, Reading r) {
    if (!Algorithm.instance.active) return r;
    final v = Algorithm.instance.value(key, r.index);
    return v == null ? null : Reading(r.index, r.timeMs, v, v * 18.0182, r.tempC);
  }

  /// Kayıt yeniyse true döner.
  bool add(String sensorId, Reading r) {
    final map = _mapFor(keyFor(sensorId));
    if (map.containsKey(r.index)) return false;
    map[r.index] = r;
    return true;
  }

  Future<void> persist(String sensorId, List<Reading> fresh) {
    if (fresh.isEmpty) return _writes;
    final file = File('${_dir.path}/${keyFor(sensorId)}.csv');
    final text = fresh.map((r) => '${r.toCsv()}\n').join();
    _writes = _writes.then((_) async {
      await file.writeAsString(text, mode: FileMode.append, flush: true);
    }).catchError((Object e) {
      debugPrint('Kayıt yazılamadı: $e');
    });
    return _writes;
  }

  int count(String sensorId) => _data[keyFor(sensorId)]?.length ?? 0;

  Reading? first(String sensorId) {
    final m = _data[keyFor(sensorId)];
    return (m == null || m.isEmpty) ? null : m[m.firstKey()];
  }

  Reading? latest(String sensorId) {
    final m = _data[keyFor(sensorId)];
    return (m == null || m.isEmpty) ? null : m[m.lastKey()];
  }

  static const officialLife = Duration(days: 14);
  // JugglucoNG'nin EU sensör için kullandığı tahmini süre.
  static const expectedLife = Duration(hours: 572, minutes: -19);

  /// Sensör dakikada bir kayıt üretir: başlangıç = son kayıt - sıra no.
  DateTime? sensorStart(String sensorId) {
    final r = latest(sensorId);
    return r?.time.subtract(Duration(minutes: r.index));
  }

  /// Tüm sensörlerin [from, to] aralığındaki kayıtları, zamana göre sıralı.
  List<Reading> between(DateTime from, DateTime to, {bool raw = false}) {
    final a = from.millisecondsSinceEpoch;
    final b = to.millisecondsSinceEpoch;
    final out = <Reading>[];
    for (final entry in _data.entries) {
      final m = entry.value;
      if (m.isEmpty || m[m.lastKey()]!.timeMs < a) continue;
      for (final r in m.values) {
        if (r.timeMs >= a && r.timeMs <= b && r.mgdl > 0) {
          final v = base(entry.key, r);
          if (v != null) {
            out.add(raw ? v : Calibrations.instance.apply(entry.key, v));
          }
        }
      }
    }
    out.sort((x, y) => x.timeMs.compareTo(y.timeMs));
    return out;
  }

  /// [at] anından önceki 15 dakikanın kalibrasyonsuz eğimi (mg/dL/dk).
  double? slope(DateTime at) {
    final list =
        between(at.subtract(const Duration(minutes: 15)), at, raw: true);
    if (list.length < 4) return null;
    var sx = 0.0, sy = 0.0, sxx = 0.0, sxy = 0.0;
    for (final r in list) {
      final t = (r.timeMs - at.millisecondsSinceEpoch) / 60000;
      sx += t;
      sy += r.mgdl;
      sxx += t * t;
      sxy += t * r.mgdl;
    }
    final d = list.length * sxx - sx * sx;
    return d == 0 ? null : (list.length * sxy - sx * sy) / d;
  }

  /// En yeniden eskiye son [n] kayıt.
  List<Reading> recent(String sensorId, int n) {
    final m = _data[keyFor(sensorId)];
    final out = <Reading>[];
    if (m == null) return out;
    var k = m.lastKey();
    while (k != null && out.length < n) {
      out.add(m[k]!);
      k = m.lastKeyBefore(k);
    }
    return out;
  }
}

import 'package:flutter/foundation.dart';
import 'package:sibalgo/sibalgo.dart';

import 'store.dart';

/// Sibionics orijinal algoritması. Sırayla çalışır: sensörün tüm kayıtları
/// baştan beslenir, yeni gelenler üstüne eklenir. Sonuçlar bellekte tutulur.
class Algorithm extends ChangeNotifier {
  Algorithm._();
  static final Algorithm instance = Algorithm._();

  final SibAlgo? _lib = SibAlgo.open();
  final Map<String, Map<int, double>> _values = {};
  String _coreKey = ''; // yerel çekirdek şu an hangi sensörün durumunda
  int _lastFed = 0;
  int _fedCount = 0;
  Future<void>? _running;
  bool _dirty = false;

  int done = 0;
  int total = 0;

  bool get available => _lib != null;
  bool get busy => _running != null;

  /// Kullanıcı seçtiyse ve kütüphane yüklendiyse true.
  bool get active => available && AppSettings.instance.useOriginal;

  double? value(String key, int index) {
    final v = _values[key]?[index];
    return v != null && v.isFinite && v > 0 ? v : null;
  }

  /// Hassasiyet değişince her şey baştan hesaplanır.
  Future<void> recompute() async {
    await _running;
    _values.clear();
    _coreKey = '';
    notifyListeners();
    await update();
  }

  Future<void> update() {
    if (!active) return Future.value();
    _dirty = true;
    return _running ??= _run().whenComplete(() {
      _running = null;
      notifyListeners();
    });
  }

  Future<void> _run() async {
    // Önce bir mikro görev bekle ki _running atanmış olsun.
    await Future<void>.value();
    while (_dirty) {
      _dirty = false;
      final store = ReadingStore.instance;
      // En güncel sensör en sona: çekirdek onun durumunda kalsın.
      final keys = store.keys.toList()
        ..sort((a, b) =>
            store.all(a).last.timeMs.compareTo(store.all(b).last.timeMs));
      for (final key in keys) {
        await _process(key);
      }
    }
  }

  Future<void> _process(String key) async {
    final rows = ReadingStore.instance.all(key).toList();
    final values = _values.putIfAbsent(key, () => <int, double>{});
    final missing = rows.where((r) => !values.containsKey(r.index)).length;
    if (missing == 0) return;

    var resume = key == _coreKey &&
        rows.where((r) => r.index <= _lastFed).length == _fedCount;
    if (!resume) {
      // Farklı sensör ya da araya eski kayıt girdi: baştan hesapla.
      _lib!.reset(AppSettings.instance.sensitivity);
      values.clear();
      _coreKey = key;
      _lastFed = 0;
      _fedCount = 0;
    }

    final todo = rows.where((r) => r.index > _lastFed).toList();
    total = todo.length;
    done = 0;
    final liveAfter = DateTime.now().millisecondsSinceEpoch - 3 * 60 * 1000;
    for (final r in todo) {
      final v = _lib!.process(r.mmol, r.tempC, r.index, r.timeMs >= liveAfter);
      values[r.index] = v; // geçersizse de işlendi sayılır
      _lastFed = r.index;
      _fedCount++;
      done++;
      if (done % 200 == 0) {
        notifyListeners();
        await Future<void>.delayed(Duration.zero); // ekran donmasın
      }
    }
  }
}

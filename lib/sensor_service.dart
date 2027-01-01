import 'l10n.dart';
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import 'alerts.dart';
import 'algorithm.dart';
import 'insulin.dart';
import 'live_activity.dart';
import 'calibration.dart';
import 'nightscout.dart';
import 'sibionics_protocol.dart';
import 'smoothing.dart';
import 'store.dart';

enum LinkState { disconnected, connecting, connected }

/// Sensör bağlantısı ekranlardan bağımsız yaşar: sekme değişince kopmaz.
class SensorService extends ChangeNotifier {
  SensorService._();
  static final SensorService instance = SensorService._();

  final _settings = AppSettings.instance;
  final _store = ReadingStore.instance;

  String sensorId = '';
  String sensorName = '';
  LinkState link = LinkState.disconnected;

  /// Kullanıcı bağlı kalmak istiyor mu? (false ise otomatik bağlanmaz)
  bool wantConnected = false;

  bool loadingHistory = false;
  int? battery;
  V120Entry? lastEntry;
  int sessionReceived = 0;
  final List<String> log = [];

  DateTime? nsLastAttempt;
  DateTime? nsLastSuccess;
  String nsLastError = '';

  BluetoothDevice? _device;
  BluetoothCharacteristic? _writeChar;
  StreamSubscription<List<int>>? _dataSub;
  StreamSubscription<BluetoothConnectionState>? _stateSub;
  Timer? _retryTimer;
  Timer? _loadingTimer;
  Timer? _batteryTimer;
  Timer? _watchdog;
  BluetoothCharacteristic? _batteryChar;
  int _session = 0; // eski bağlantı denemelerini geçersiz kılmak için
  int _lastIndex = 1;

  final Map<int, V120Entry> _pendingUpload = {};
  bool _uploading = false;

  bool get hasSensor => sensorId.isNotEmpty;
  /// Kalibrasyon uygulanmış son değer.
  Reading? get latest {
    final r = hasSensor ? _store.latest(sensorId) : null;
    if (r == null) return null;
    final key = ReadingStore.keyFor(sensorId);
    final v = _store.base(key, r);
    // 0 ya da geçersiz değer gerçek ölçüm sayılmaz.
    if (v == null || !(v.mgdl > 0)) return null;
    return Calibrations.instance.apply(key, v);
  }

  void init() {
    final p = _settings.prefs;
    sensorId = p.getString('sensor_id') ?? '';
    sensorName = p.getString('sensor_name') ?? '';
    wantConnected = p.getBool('want_connected') ?? false;
    battery = p.getInt('battery_${ReadingStore.keyFor(sensorId)}');
    if (hasSensor && wantConnected) {
      _device = BluetoothDevice.fromId(sensorId);
      _connect();
    }
  }

  void addLog(String s) {
    final t = DateTime.now().toIso8601String().substring(11, 19);
    log.add('$t $s');
    if (log.length > 600) log.removeRange(0, 100);
    notifyListeners();
  }

  /// Tarama ekranından seçilen sensöre bağlan.
  Future<void> connectTo(BluetoothDevice device, String name) async {
    await _teardown();
    final id = device.remoteId.str;
    if (id != sensorId) {
      _pendingUpload.clear();
      lastEntry = null;
      battery = _settings.prefs.getInt('battery_${ReadingStore.keyFor(id)}');
    }
    sensorId = id;
    sensorName = name.isEmpty ? 'Sensör' : name;
    _device = device;
    wantConnected = true;
    await _settings.prefs.setString('sensor_id', sensorId);
    await _settings.prefs.setString('sensor_name', sensorName);
    await _settings.prefs.setBool('want_connected', true);
    await _connect();
  }

  Future<void> reconnect() async {
    if (!hasSensor) return;
    await connectTo(_device ?? BluetoothDevice.fromId(sensorId), sensorName);
  }

  Future<void> disconnectByUser() async {
    wantConnected = false;
    await _settings.prefs.setBool('want_connected', false);
    await _teardown();
    try {
      await Alerts.instance.cancelSignalLoss();
    } catch (_) {}
    await LiveActivity.end();
    addLog(tr('Bağlantı kullanıcı tarafından kesildi'));
  }

  Future<void> _teardown() async {
    _session++;
    _retryTimer?.cancel();
    _batteryTimer?.cancel();
    _watchdog?.cancel();
    _batteryChar = null;
    _stopLoading();
    await _dataSub?.cancel();
    await _stateSub?.cancel();
    _dataSub = null;
    _stateSub = null;
    _writeChar = null;
    link = LinkState.disconnected;
    notifyListeners();
    try {
      await _device?.disconnect();
    } catch (e) {
      addLog(trf('Kesme hatası: {0}', [e]));
    }
  }

  /// Bağlantı isteğini iOS'a bırakır. autoConnect isteği zaman aşımına uğramaz:
  /// sensör menzile girince, uygulama uyurken bile, iOS bağlanıp uygulamayı
  /// uyandırır. Kopunca da flutter_blue_plus isteği kendiliğinden yeniler.
  Future<void> _connect() async {
    final device = _device;
    if (device == null || !wantConnected) return;
    final session = ++_session;
    bool stale() => session != _session;

    _retryTimer?.cancel();
    _watchdog?.cancel();
    link = LinkState.connecting;
    notifyListeners();

    var wasUp = false;
    await _stateSub?.cancel();
    if (stale()) return;
    _stateSub = device.connectionState.listen((s) {
      if (stale()) return;
      if (s == BluetoothConnectionState.connected && !wasUp) {
        wasUp = true;
        _setup(device, session);
      } else if (s == BluetoothConnectionState.disconnected && wasUp) {
        wasUp = false;
        addLog(tr('Bağlantı koptu; sensör menzile girince kendiliğinden bağlanacak'));
        _onLinkLost();
      }
    });

    try {
      // Kütüphane Bluetooth durumunu öğrenmeden autoConnect isteği göndermez.
      if (FlutterBluePlus.adapterStateNow != BluetoothAdapterState.on) {
        addLog(tr('Bluetooth bekleniyor...'));
        await FlutterBluePlus.adapterState
            .where((s) => s == BluetoothAdapterState.on)
            .first;
        if (stale()) return;
      }
      addLog(tr('Sensör bekleniyor...'));
      await device.connect(autoConnect: true, mtu: null);
    } catch (e) {
      if (stale()) return;
      addLog(trf('HATA: {0}', [e]));
      _retryLater();
    }
  }

  /// Her (yeniden) bağlanmada servisleri açar ve kimlik doğrular.
  Future<void> _setup(BluetoothDevice device, int session) async {
    bool stale() => session != _session || !device.isConnected;

    link = LinkState.connecting;
    sessionReceived = 0;
    // Daha önce alınan son kayıttan devam et; ilk bağlantıda 1'den başlar.
    _lastIndex = _store.latest(sensorId)?.index ?? 1;
    notifyListeners();

    try {
      final mac = _parseMac(_settings.mac);
      addLog(mac == null
          ? tr('MAC yok: sıfırlarla denenecek')
          : trf('MAC kullanılıyor: {0}', [_settings.mac]));
      final key = SibionicsProtocol.deriveSessionKey();
      if (key == null) {
        addLog(tr('HATA: oturum anahtarı üretilemedi'));
        link = LinkState.disconnected;
        notifyListeners();
        return;
      }

      addLog(tr('Bağlandı, servisler aranıyor'));
      final services = await device.discoverServices();
      if (stale()) return;
      BluetoothCharacteristic? notify;
      BluetoothCharacteristic? write;
      for (final s in services) {
        addLog(trf('servis {0}', [s.uuid]));
        if (s.uuid == Guid('180f')) {
          for (final c in s.characteristics) {
            if (c.uuid == Guid('2a19')) _batteryChar = c;
          }
        }
        if (s.uuid != Guid('ff30')) continue;
        for (final c in s.characteristics) {
          addLog(trf('  karakteristik {0}', [c.uuid]));
          if (c.uuid == Guid('ff31')) notify = c;
          if (c.uuid == Guid('ff32')) write = c;
        }
      }
      if (notify == null || write == null) {
        addLog(tr('HATA: FF30/FF31/FF32 bulunamadı (bu Sibionics sensörü olmayabilir)'));
        await disconnectByUser();
        return;
      }
      _writeChar = write;
      await notify.setNotifyValue(true);
      if (stale()) return;
      await _dataSub?.cancel();
      _dataSub = notify.onValueReceived.listen(_onData);
      device.cancelWhenDisconnected(_dataSub!);
      addLog(tr('Bildirimler açık, kimlik doğrulama gönderiliyor'));
      // Yanıt gelmezse bağlantıyı baştan kur.
      _armWatchdog(const Duration(seconds: 30));
      await _send(SibionicsProtocol.buildAuthPacket(mac, key), 'auth');
    } catch (e) {
      if (stale()) return; // koptuysa iOS zaten yeniden bağlanacak
      addLog(trf('HATA: {0}', [e]));
      _retryLater();
    }
  }

  /// Süre dolana kadar beklenen yanıt ya da veri gelmezse yeniden bağlan.
  /// iOS uygulamayı uyutmuşsa sayaç ancak uyanınca çalışır.
  void _armWatchdog(Duration wait) {
    _watchdog?.cancel();
    final session = _session;
    _watchdog = Timer(wait, () {
      if (session != _session || !wantConnected) return;
      addLog(tr('Sensörden yanıt yok; yeniden bağlanılıyor'));
      _retryLater();
    });
  }

  /// Sensör yanıt veriyor: artık gerçekten bağlıyız.
  void _markAlive() {
    link = LinkState.connected;
    // Sensör dakikada bir kayıt gönderir.
    _armWatchdog(const Duration(minutes: 4));
    notifyListeners();
  }

  /// Bağlıyken bir şey ters gittiyse bağlantıyı baştan kur.
  Future<void> _retryLater() async {
    final session = ++_session;
    _onLinkLost();
    await _stateSub?.cancel();
    try {
      await _device?.disconnect();
    } catch (_) {}
    if (session != _session || !wantConnected) return;
    _retryTimer = Timer(const Duration(seconds: 3), _connect);
  }

  /// Uygulama öne gelince: bağlı değilsek isteği tazele.
  void resume() {
    if (hasSensor && wantConnected && link != LinkState.connected) _connect();
  }

  /// Standart Bluetooth pil servisi (180F / 2A19).
  Future<void> _readBattery() async {
    final c = _batteryChar;
    if (c == null || link != LinkState.connected) return;
    try {
      final v = await c.read();
      if (v.length == 1 && v.first <= 100) {
        battery = v.first;
        await _settings.prefs
            .setInt('battery_${ReadingStore.keyFor(sensorId)}', v.first);
        addLog(trf('Pil: %{0}', [v.first]));
      }
    } catch (e) {
      addLog(trf('Pil okunamadı: {0}', [e]));
    }
  }

  void _onLinkLost() {
    _watchdog?.cancel();
    _batteryTimer?.cancel();
    _batteryChar = null;
    _stopLoading();
    _writeChar = null;
    link = wantConnected ? LinkState.connecting : LinkState.disconnected;
    notifyListeners();
  }

  List<int>? _parseMac(String text) {
    final parts = text.trim().split(':');
    if (parts.length != 6) return null;
    try {
      return parts.map((p) => int.parse(p, radix: 16)).toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> _send(Uint8List data, String label) async {
    final c = _writeChar;
    if (c == null) return;
    addLog('-> $label  ${SibionicsProtocol.hex(data)}');
    try {
      final noResp = c.properties.writeWithoutResponse && !c.properties.write;
      await c.write(data, withoutResponse: noResp);
    } catch (e) {
      addLog(trf('YAZMA HATASI: {0}', [e]));
      if (c == _writeChar) await _retryLater();
    }
  }

  void _startLoading(int quietSeconds) {
    loadingHistory = true;
    _loadingTimer?.cancel();
    _loadingTimer = Timer(Duration(seconds: quietSeconds), () {
      _stopLoading();
      notifyListeners();
    });
  }

  void _stopLoading() {
    _loadingTimer?.cancel();
    loadingHistory = false;
  }

  void _onData(List<int> raw) {
    final bytes = Uint8List.fromList(raw);
    final r = SibionicsProtocol.parseV120(bytes);
    if (r.entries == null) addLog('<- ${SibionicsProtocol.hex(bytes)}');

    if (r.authRequired) {
      addLog(tr('Sensör kimlik doğrulama istiyor'));
    } else if (r.checksumError) {
      addLog(tr('Checksum hatası'));
    } else if (r.handshake != null) {
      addLog(trf('Yanıt: {0}', [r.handshake]));
      switch (r.handshake!) {
        case ResponseType.authAccepted:
          _markAlive();
          addLog(tr('*** KİMLİK DOĞRULAMA KABUL EDİLDİ ***'));
          _startLoading(20);
          // Önce el sıkışma bitsin, sonra pil okunsun; saatte bir yenilensin.
          _batteryTimer?.cancel();
          _batteryTimer = Timer(const Duration(seconds: 10), () {
            _readBattery();
            _batteryTimer = Timer.periodic(
                const Duration(hours: 1), (_) => _readBattery());
          });
          _send(SibionicsProtocol.buildActivationPacket(), 'activation');
          break;
        case ResponseType.timeSyncNeeded:
          _send(SibionicsProtocol.buildTimeSyncPacket(), 'time-sync');
          break;
        case ResponseType.dataRequested:
          _send(SibionicsProtocol.buildDataRequestPacket(_lastIndex), 'data-request');
          break;
        case ResponseType.streamingReady:
          addLog(tr('Akış hazır'));
          break;
      }
    } else if (r.entries != null) {
      _onEntries(r.entries!);
    } else if (r.unknown != null) {
      addLog(trf('Bilinmeyen paket (çözülmüş): {0}', [SibionicsProtocol.hex(r.unknown!)]));
    }
  }

  void _onEntries(List<V120Entry> list) {
    if (list.isEmpty) return;
    _markAlive();
    if (lastEntry == null || list.last.index >= lastEntry!.index) {
      lastEntry = list.last;
    }
    final fresh = <Reading>[];
    for (final e in list) {
      if (e.index > _lastIndex) _lastIndex = e.index;
      final reading = Reading(e.index, e.eventTimeMs, e.rawMmol.toDouble(),
          e.rawMgdl.toDouble(), e.temperatureC.toDouble());
      if (_store.add(sensorId, reading)) fresh.add(reading);
    }
    _store.persist(sensorId, fresh);
    sessionReceived += fresh.length;

    final age = DateTime.now().millisecondsSinceEpoch - list.last.eventTimeMs;
    if (age < 3 * 60 * 1000) {
      _stopLoading(); // güncel zamana yetiştik
    } else if (loadingHistory || list.length > 5) {
      _startLoading(8);
    }

    addLog(trf('Paket: #{0}-#{1} ({2} kayıt)', [list.first.index, list.last.index, list.length]));
    // Algoritma seçiliyse önce hesapla, sonra yükle.
    Algorithm.instance.update().catchError((Object e) {
      addLog(trf('HATA: {0}', [e]));
    }).then((_) async {
      _queueUpload(list);
      final measured = latest;
      if (measured == null) {
        // Değer hesaplanamadı: alarm sessizce atlanmasın.
        final newest = _store.latest(sensorId);
        if (newest != null) {
          try {
            await Alerts.instance.onUnreadable(newest.time);
          } catch (e) {
            addLog(trf('Bildirim hatası: {0}', [e]));
          }
        }
        return;
      }
      // Çok düşük değerler yumuşatmayla gizlenmesin.
      final r = measured.mgdl < 54 ? measured : Smoothing.current(measured)!;
      await LiveActivity.update();
      Insulin.instance.sync(); // bekleyen dozları da gönder
      try {
        await Alerts.instance.onReading(r);
      } catch (e) {
        addLog(trf('Bildirim hatası: {0}', [e]));
      }
    });
  }

  Future<String?> testNightscout() =>
      NightscoutUploader(_settings.nsUrl, _settings.nsSecret).test();

  void _queueUpload(List<V120Entry> entries) {
    if (!_settings.nsEnabled) return;
    final done = _settings.prefs.getInt('ns_last_${ReadingStore.keyFor(sensorId)}') ?? 0;
    for (final e in entries) {
      if (e.index > done) _pendingUpload[e.index] = e;
    }
    _upload();
  }

  Future<void> _upload() async {
    if (_uploading) return;
    _uploading = true;
    final key = 'ns_last_${ReadingStore.keyFor(sensorId)}';
    try {
      while (_settings.nsEnabled) {
        // Sadece son 20 dakikanın kayıtları yüklenir.
        final cutoff = DateTime.now().millisecondsSinceEpoch - 20 * 60 * 1000;
        _pendingUpload.removeWhere((_, e) => e.eventTimeMs < cutoff);
        final calKey = ReadingStore.keyFor(sensorId);
        final algo = Algorithm.instance;
        final batch = _pendingUpload.values
            .where((e) => !algo.active || algo.value(calKey, e.index) != null)
            .toList()
          ..sort((a, b) => a.index.compareTo(b.index));
        if (batch.isEmpty) break;
        nsLastAttempt = DateTime.now();
        final cal = Calibrations.instance;
        final smoothed = <int, double>{};
        if (_settings.smoothMode != 0 && _settings.smoothSent) {
          DateTime at(int ms) => DateTime.fromMillisecondsSinceEpoch(ms);
          for (final r in Smoothing.range(
              at(batch.first.eventTimeMs), at(batch.last.eventTimeMs), true)) {
            smoothed[r.timeMs] = r.mgdl.toDouble();
          }
        }
        final err = await NightscoutUploader(_settings.nsUrl, _settings.nsSecret)
            .upload(
          batch,
          mgdl: (e) {
            final soft = smoothed[e.eventTimeMs];
            if (soft != null) return soft;
            final v = algo.active ? algo.value(calKey, e.index) : null;
            return cal.value(
                calKey, v == null ? e.rawMgdl : v * 18.0182, e.eventTimeMs);
          },
          device: 'Sibionics-iOS-${algo.active ? 'original' : 'raw'}'
              '${cal.of(calKey).isEmpty ? '' : '-calibrated'}',
        );
        if (err != null) {
          nsLastError = '$err';
          addLog(trf('Nightscout HATASI: {0}', [err]));
          break;
        }
        nsLastError = '';
        nsLastSuccess = DateTime.now();
        for (final e in batch) {
          _pendingUpload.remove(e.index);
        }
        await _settings.prefs.setInt(key, batch.last.index);
        addLog(trf('Nightscout: {0} kayıt yüklendi', [batch.length]));
      }
    } catch (e) {
      nsLastError = '$e';
      addLog(trf('Nightscout HATASI: {0}', [e]));
    } finally {
      _uploading = false;
    }
  }
}

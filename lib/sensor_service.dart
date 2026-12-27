import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import 'nightscout.dart';
import 'sibionics_protocol.dart';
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
  int _session = 0; // eski bağlantı denemelerini geçersiz kılmak için
  int _retries = 0;
  int _lastIndex = 1;

  final Map<int, V120Entry> _pendingUpload = {};
  bool _uploading = false;

  bool get hasSensor => sensorId.isNotEmpty;
  Reading? get latest => hasSensor ? _store.latest(sensorId) : null;

  void init() {
    final p = _settings.prefs;
    sensorId = p.getString('sensor_id') ?? '';
    sensorName = p.getString('sensor_name') ?? '';
    wantConnected = p.getBool('want_connected') ?? false;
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
    if (id != sensorId) _pendingUpload.clear();
    sensorId = id;
    sensorName = name.isEmpty ? 'Sensör' : name;
    _device = device;
    wantConnected = true;
    _retries = 0;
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
    addLog('Bağlantı kullanıcı tarafından kesildi');
  }

  Future<void> _teardown() async {
    _session++;
    _retryTimer?.cancel();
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
      addLog('Kesme hatası: $e');
    }
  }

  Future<void> _connect() async {
    final device = _device;
    if (device == null || !wantConnected) return;
    final session = ++_session;
    bool stale() => session != _session;

    _retryTimer?.cancel();
    link = LinkState.connecting;
    sessionReceived = 0;
    // Daha önce alınan son kayıttan devam et; ilk bağlantıda 1'den başlar.
    _lastIndex = _store.latest(sensorId)?.index ?? 1;
    notifyListeners();

    try {
      if (FlutterBluePlus.adapterStateNow != BluetoothAdapterState.on) {
        addLog('Bluetooth bekleniyor...');
        await FlutterBluePlus.adapterState
            .where((s) => s == BluetoothAdapterState.on)
            .first;
        if (stale()) return;
      }

      final mac = _parseMac(_settings.mac);
      addLog(mac == null
          ? 'MAC yok: sıfırlarla denenecek'
          : 'MAC kullanılıyor: ${_settings.mac}');
      final key = SibionicsProtocol.deriveSessionKey();
      if (key == null) {
        addLog('HATA: oturum anahtarı üretilemedi');
        link = LinkState.disconnected;
        notifyListeners();
        return;
      }

      addLog('Bağlanılıyor...');
      await device.connect(timeout: const Duration(seconds: 20));
      if (stale()) return;

      var wasUp = false;
      await _stateSub?.cancel();
      _stateSub = device.connectionState.listen((s) {
        if (stale()) return;
        if (s == BluetoothConnectionState.connected) wasUp = true;
        if (s == BluetoothConnectionState.disconnected && wasUp) {
          wasUp = false;
          addLog('Bağlantı koptu');
          _scheduleRetry();
        }
      });

      addLog('Bağlandı, servisler aranıyor');
      final services = await device.discoverServices();
      if (stale()) return;
      BluetoothCharacteristic? notify;
      BluetoothCharacteristic? write;
      for (final s in services) {
        addLog('servis ${s.uuid}');
        if (s.uuid != Guid('ff30')) continue;
        for (final c in s.characteristics) {
          addLog('  karakteristik ${c.uuid}');
          if (c.uuid == Guid('ff31')) notify = c;
          if (c.uuid == Guid('ff32')) write = c;
        }
      }
      if (notify == null || write == null) {
        addLog('HATA: FF30/FF31/FF32 bulunamadı (bu Sibionics sensörü olmayabilir)');
        await disconnectByUser();
        return;
      }
      _writeChar = write;
      await notify.setNotifyValue(true);
      if (stale()) return;
      await _dataSub?.cancel();
      _dataSub = notify.onValueReceived.listen(_onData);
      device.cancelWhenDisconnected(_dataSub!);
      link = LinkState.connected;
      addLog('Bildirimler açık, kimlik doğrulama gönderiliyor');
      await _send(SibionicsProtocol.buildAuthPacket(mac, key), 'auth');
    } catch (e) {
      if (stale()) return;
      addLog('HATA: $e');
      try {
        await device.disconnect();
      } catch (_) {}
      if (!stale()) _scheduleRetry();
    }
  }

  void _scheduleRetry() {
    _stopLoading();
    _writeChar = null;
    link = LinkState.disconnected;
    _retryTimer?.cancel();
    if (wantConnected) {
      _retries++;
      final wait = _retries < 6 ? _retries * 5 : 30;
      addLog('$wait sn sonra yeniden denenecek');
      _retryTimer = Timer(Duration(seconds: wait), _connect);
    }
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
      addLog('YAZMA HATASI: $e');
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
      addLog('Sensör kimlik doğrulama istiyor');
    } else if (r.checksumError) {
      addLog('Checksum hatası');
    } else if (r.handshake != null) {
      addLog('Yanıt: ${r.handshake}');
      switch (r.handshake!) {
        case ResponseType.authAccepted:
          addLog('*** KİMLİK DOĞRULAMA KABUL EDİLDİ ***');
          _retries = 0;
          _startLoading(20);
          _send(SibionicsProtocol.buildActivationPacket(), 'activation');
          break;
        case ResponseType.timeSyncNeeded:
          _send(SibionicsProtocol.buildTimeSyncPacket(), 'time-sync');
          break;
        case ResponseType.dataRequested:
          _send(SibionicsProtocol.buildDataRequestPacket(_lastIndex), 'data-request');
          break;
        case ResponseType.streamingReady:
          addLog('Akış hazır');
          break;
      }
    } else if (r.entries != null) {
      _onEntries(r.entries!);
    } else if (r.unknown != null) {
      addLog('Bilinmeyen paket (çözülmüş): ${SibionicsProtocol.hex(r.unknown!)}');
    }
  }

  void _onEntries(List<V120Entry> list) {
    if (list.isEmpty) return;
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

    addLog('Paket: #${list.first.index}-#${list.last.index} (${list.length} kayıt)');
    _queueUpload(list);
  }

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
        if (_pendingUpload.isEmpty) break;
        final batch = _pendingUpload.values.toList()
          ..sort((a, b) => a.index.compareTo(b.index));
        nsLastAttempt = DateTime.now();
        final err = await NightscoutUploader(_settings.nsUrl, _settings.nsSecret)
            .upload(batch);
        if (err != null) {
          nsLastError = '$err';
          addLog('Nightscout HATASI: $err');
          break;
        }
        nsLastError = '';
        nsLastSuccess = DateTime.now();
        for (final e in batch) {
          _pendingUpload.remove(e.index);
        }
        await _settings.prefs.setInt(key, batch.last.index);
        addLog('Nightscout: ${batch.length} kayıt yüklendi');
      }
    } catch (e) {
      nsLastError = '$e';
      addLog('Nightscout HATASI: $e');
    } finally {
      _uploading = false;
    }
  }
}

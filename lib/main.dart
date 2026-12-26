import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'nightscout.dart';
import 'qr_identity.dart';
import 'qr_scan_page.dart';
import 'sibionics_protocol.dart';

void main() => runApp(MaterialApp(
      title: 'Juggluco4iOS',
      themeMode: ThemeMode.dark,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
            seedColor: Colors.teal, brightness: Brightness.dark),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFF101114),
        colorScheme: ColorScheme.fromSeed(
            seedColor: Colors.teal, brightness: Brightness.dark),
      ),
      home: const ScanPage(),
    ));

class ScanPage extends StatefulWidget {
  const ScanPage({super.key});
  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  List<ScanResult> results = [];
  StreamSubscription<List<ScanResult>>? sub;
  bool scanning = false;
  final qrCtl = TextEditingController();
  QrIdentity? identity;
  String qrMessage = '';
  String status = '';
  StreamSubscription<BluetoothAdapterState>? adapterSub;

  @override
  void initState() {
    super.initState();
    loadQr();
    sub = FlutterBluePlus.scanResults.listen((r) {
      final list = r.toList();
      if (mounted) setState(() => results = list);
    });
    adapterSub = FlutterBluePlus.adapterState.listen((st) {
      if (!mounted) return;
      if (st == BluetoothAdapterState.on) {
        if (!scanning) scan();
      } else if (st == BluetoothAdapterState.unauthorized) {
        setState(() => status =
            'BLUETOOTH İZNİ YOK. Ayarlar → Gizlilik ve Güvenlik → Bluetooth → Juggluco4iOS\'u aç.');
      } else if (st == BluetoothAdapterState.off) {
        setState(() => status = 'Bluetooth kapalı. Denetim Merkezi\'nden aç.');
      }
    });
  }

  Future<void> loadQr() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString('qr_raw') ?? '';
    if (!mounted) return;
    setState(() {
      qrCtl.text = raw;
      identity = QrIdentity.parse(raw);
      qrMessage = raw.isEmpty ? '' : (identity == null ? 'Metin tanınmadı' : (identity!.serialOnly ? 'Seri no kabul edildi: ${identity!.shortView}' : 'Sensör: ${identity!.shortView}'));
    });
  }

  Future<void> saveQr() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('qr_raw', qrCtl.text.trim());
    final id = QrIdentity.parse(qrCtl.text);
    setState(() {
      identity = id;
      qrMessage = qrCtl.text.trim().isEmpty
          ? ''
          : (id == null ? 'Metin tanınmadı' : (id.serialOnly ? 'Seri no kabul edildi: ${id.shortView}' : 'Sensör: ${id.shortView}'));
    });
  }

  String nameOf(ScanResult r) => r.device.platformName.isNotEmpty
      ? r.device.platformName
      : r.advertisementData.advName;

  bool hasFf30(ScanResult r) =>
      r.advertisementData.serviceUuids.any((g) => g == Guid('ff30'));

  bool hasSibMfg(ScanResult r) =>
      r.advertisementData.manufacturerData.containsKey(0x55AA);

  bool isMatch(ScanResult r) =>
      identity != null && identity!.matchesAdvertisedName(nameOf(r));

  Future<void> scan() async {
    setState(() {
      scanning = true;
      status = 'Bluetooth durumu kontrol ediliyor...';
      results = [];
    });
    try {
      var st = FlutterBluePlus.adapterStateNow;
      if (st == BluetoothAdapterState.unknown) {
        st = await FlutterBluePlus.adapterState
            .where((x) => x != BluetoothAdapterState.unknown)
            .first
            .timeout(const Duration(seconds: 6));
      }
      if (st == BluetoothAdapterState.unauthorized) {
        setState(() => status =
            'BLUETOOTH İZNİ YOK. Ayarlar → Gizlilik ve Güvenlik → Bluetooth → Juggluco4iOS\'u aç.');
        return;
      }
      if (st != BluetoothAdapterState.on) {
        setState(() => status = 'Bluetooth kapalı veya hazır değil (durum: $st). Denetim Merkezi\'nden aç.');
        return;
      }
      setState(() => status = 'Taranıyor (15 sn)... durum: $st');
      await FlutterBluePlus.startScan(timeout: const Duration(seconds: 15));
      await FlutterBluePlus.isScanning
          .where((x) => x == false)
          .first
          .timeout(const Duration(seconds: 25));
      if (mounted) {
        setState(() => status = 'Tarama bitti. ${results.length} cihaz bulundu.');
      }
    } catch (e) {
      if (mounted) setState(() => status = 'HATA: $e');
    } finally {
      if (mounted) setState(() => scanning = false);
    }
  }

  @override
  void dispose() {
    sub?.cancel();
    adapterSub?.cancel();
    FlutterBluePlus.stopScan();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sorted = [...results]..sort((a, b) {
        int rank(ScanResult r) =>
            isMatch(r) ? 0 : ((hasFf30(r) || hasSibMfg(r)) ? 1 : 2);
        final ma = rank(a);
        final mb = rank(b);
        if (ma != mb) return ma.compareTo(mb);
        return b.rssi.compareTo(a.rssi);
      });
    return Scaffold(
      appBar: AppBar(title: const Text('Juggluco4iOS')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: TextField(
            controller: qrCtl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'QR metni veya QR altındaki seri no',
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => saveQr(),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.qr_code_scanner),
              label: const Text('Kamerayla Oku'),
              onPressed: () async {
                final v = await Navigator.push<String>(
                    context, MaterialPageRoute(builder: (_) => const QrScanPage()));
                if (v != null && v.isNotEmpty) {
                  qrCtl.text = v;
                  await saveQr();
                }
              },
            ),
          ),
        ),
        if (qrMessage.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Align(alignment: Alignment.centerLeft, child: Text(qrMessage)),
          ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: ElevatedButton(
            onPressed: scanning ? null : scan,
            child: Text(scanning ? 'Taranıyor...' : 'Yeniden Tara'),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(status.isEmpty ? '${results.length} cihaz bulundu' : '$status  (${results.length} cihaz)'),
        ),
        Expanded(
          child: ListView(
            children: sorted
                .map((r) => ListTile(
                      leading: Icon(
                          isMatch(r)
                              ? Icons.check_circle
                              : ((hasFf30(r) || hasSibMfg(r)) ? Icons.sensors : Icons.bluetooth),
                          color: isMatch(r) || hasFf30(r) || hasSibMfg(r) ? Colors.green : null),
                      title: Text(nameOf(r).isEmpty ? '(isimsiz)' : nameOf(r)),
                      subtitle: Text(
                          '${isMatch(r) ? "QR ile eşleşti  |  " : ""}${hasFf30(r) ? "FF30 servisi VAR  |  " : ""}${hasSibMfg(r) ? "Sibionics olabilir  |  " : ""}${r.device.remoteId}  |  RSSI ${r.rssi}'
                          '${r.advertisementData.serviceUuids.isEmpty ? "" : "\nservis: ${r.advertisementData.serviceUuids.join(", ")}"}'),
                      isThreeLine: r.advertisementData.serviceUuids.isNotEmpty,
                      onTap: () {
                        FlutterBluePlus.stopScan();
                        Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => SensorPage(device: r.device)))
                            .then((_) {
                          if (mounted && !scanning) scan();
                        });
                      },
                    ))
                .toList(),
          ),
        ),
      ]),
    );
  }
}

class SensorPage extends StatefulWidget {
  final BluetoothDevice device;
  const SensorPage({super.key, required this.device});
  @override
  State<SensorPage> createState() => _SensorPageState();
}

class _SensorPageState extends State<SensorPage> {
  final List<String> log = [];
  final macCtl = TextEditingController();
  final nsUrlCtl = TextEditingController();
  final nsSecretCtl = TextEditingController();
  bool nsEnabled = false;
  int lastUploadedIndex = 0;
  StreamSubscription<List<int>>? dataSub;
  BluetoothCharacteristic? writeChar;
  int lastIndex = 1;
  bool running = false;
  bool showSettings = true;
  V120Entry? latest;
  int received = 0;

  @override
  void initState() {
    super.initState();
    loadPrefs();
  }

  Future<void> loadPrefs() async {
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      nsUrlCtl.text = p.getString('ns_url') ?? '';
      nsSecretCtl.text = p.getString('ns_secret') ?? '';
      macCtl.text = p.getString('mac') ?? '';
      nsEnabled = p.getBool('ns_enabled') ?? false;
    });
  }

  Future<void> savePrefs() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('ns_url', nsUrlCtl.text.trim());
    await p.setString('ns_secret', nsSecretCtl.text);
    await p.setString('mac', macCtl.text.trim());
    await p.setBool('ns_enabled', nsEnabled);
  }

  Future<void> uploadEntries(List<V120Entry> entries) async {
    if (!nsEnabled) return;
    final cutoff = DateTime.now().millisecondsSinceEpoch - 20 * 60 * 1000;
    final fresh = entries
        .where((e) => e.index > lastUploadedIndex && e.eventTimeMs >= cutoff)
        .toList();
    if (fresh.isEmpty) return;
    final err = await NightscoutUploader(nsUrlCtl.text, nsSecretCtl.text).upload(fresh);
    if (err == null) {
      for (final e in fresh) {
        if (e.index > lastUploadedIndex) lastUploadedIndex = e.index;
      }
      add('Nightscout: ${fresh.length} kayıt yüklendi');
    } else {
      add('Nightscout HATASI: $err');
    }
  }

  void add(String s) {
    final t = DateTime.now().toIso8601String().substring(11, 19);
    if (!mounted) return;
    setState(() {
      log.add('$t $s');
      if (log.length > 600) log.removeRange(0, 100);
    });
  }

  List<int>? parseMac(String text) {
    final parts = text.trim().split(':');
    if (parts.length != 6) return null;
    try {
      return parts.map((p) => int.parse(p, radix: 16)).toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> send(Uint8List data, String label) async {
    final c = writeChar;
    if (c == null) return;
    add('-> $label  ${SibionicsProtocol.hex(data)}');
    try {
      final noResp = c.properties.writeWithoutResponse && !c.properties.write;
      await c.write(data, withoutResponse: noResp);
    } catch (e) {
      add('YAZMA HATASI: $e');
    }
  }

  Future<void> start() async {
    if (running) return;
    await savePrefs();
    setState(() => running = true);
    try {
      final mac = parseMac(macCtl.text);
      add(mac == null ? 'MAC yok: sıfırlarla denenecek' : 'MAC kullanılıyor: ${macCtl.text}');
      final key = SibionicsProtocol.deriveSessionKey();
      if (key == null) {
        add('HATA: oturum anahtarı üretilemedi');
        return;
      }
      add('Bağlanılıyor...');
      await widget.device.connect(timeout: const Duration(seconds: 20));
      add('Bağlandı, servisler aranıyor');
      final services = await widget.device.discoverServices();
      BluetoothCharacteristic? notify;
      for (final s in services) {
        add('servis ${s.uuid}');
        if (s.uuid == Guid('ff30')) {
          for (final c in s.characteristics) {
            add('  karakteristik ${c.uuid}');
            if (c.uuid == Guid('ff31')) notify = c;
            if (c.uuid == Guid('ff32')) writeChar = c;
          }
        }
      }
      if (notify == null || writeChar == null) {
        add('HATA: FF30/FF31/FF32 bulunamadı (bu Sibionics sensörü olmayabilir)');
        return;
      }
      await notify.setNotifyValue(true);
      dataSub = notify.onValueReceived.listen(onData);
      widget.device.cancelWhenDisconnected(dataSub!);
      add('Bildirimler açık, kimlik doğrulama gönderiliyor');
      await send(SibionicsProtocol.buildAuthPacket(mac, key), 'auth');
    } catch (e) {
      add('HATA: $e');
    } finally {
      if (mounted) setState(() => running = false);
    }
  }

  void onData(List<int> raw) {
    final bytes = Uint8List.fromList(raw);
    final r = SibionicsProtocol.parseV120(bytes);
    if (r.entries == null) {
      add('<- ${SibionicsProtocol.hex(bytes)}');
    }
    if (r.authRequired) {
      add('Sensör kimlik doğrulama istiyor');
    } else if (r.checksumError) {
      add('Checksum hatası');
    } else if (r.handshake != null) {
      add('Yanıt: ${r.handshake}');
      switch (r.handshake!) {
        case ResponseType.authAccepted:
          add('*** KİMLİK DOĞRULAMA KABUL EDİLDİ ***');
          if (mounted) setState(() => showSettings = false);
          send(SibionicsProtocol.buildActivationPacket(), 'activation');
          break;
        case ResponseType.timeSyncNeeded:
          send(SibionicsProtocol.buildTimeSyncPacket(), 'time-sync');
          break;
        case ResponseType.dataRequested:
          send(SibionicsProtocol.buildDataRequestPacket(lastIndex), 'data-request');
          break;
        case ResponseType.streamingReady:
          add('Akış hazır');
          break;
      }
    } else if (r.entries != null) {
      final list = r.entries!;
      if (list.isEmpty) return;
      for (final e in list) {
        if (e.index > lastIndex) lastIndex = e.index;
        if (latest == null || e.index > latest!.index) latest = e;
      }
      received += list.length;
      final last = list.last;
      add('Paket: #${list.first.index}-#${last.index} (${list.length} kayıt), '
          'son ${last.rawMmol.toStringAsFixed(1)} mmol/L');
      if (mounted) setState(() {});
      uploadEntries(list);
    } else if (r.unknown != null) {
      add('Bilinmeyen paket (çözülmüş): ${SibionicsProtocol.hex(r.unknown!)}');
    }
  }

  @override
  void dispose() {
    dataSub?.cancel();
    widget.device.disconnect();
    super.dispose();
  }

  Widget latestCard() {
    final e = latest;
    if (e == null) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: Text('Henüz değer yok'),
      );
    }
    final age = DateTime.now()
        .difference(DateTime.fromMillisecondsSinceEpoch(e.eventTimeMs));
    final ageText = age.inMinutes < 1 ? 'şimdi' : '${age.inMinutes} dk önce';
    return Card(
      margin: const EdgeInsets.all(8),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(children: [
          Text('${e.rawMmol.toStringAsFixed(1)} mmol/L',
              style: const TextStyle(fontSize: 42, fontWeight: FontWeight.bold)),
          Text('${e.rawMgdl.round()} mg/dL   •   ${e.temperatureC.toStringAsFixed(1)} °C'),
          const SizedBox(height: 4),
          Text('Kayıt #${e.index}  •  $ageText  •  ham değer',
              style: const TextStyle(fontSize: 12)),
          Text('Alınan toplam kayıt: $received', style: const TextStyle(fontSize: 12)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shown = log.length > 300 ? 300 : log.length;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.device.platformName.isNotEmpty
            ? widget.device.platformName
            : 'Sensör'),
        actions: [
          IconButton(
            icon: const Icon(Icons.copy),
            tooltip: 'Log kopyala',
            onPressed: () => Clipboard.setData(ClipboardData(
                text: log.reversed.take(300).toList().reversed.join('\n'))),
          ),
        ],
      ),
      body: Column(children: [
        latestCard(),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            ElevatedButton(
              onPressed: running ? null : start,
              child: const Text('Bağlan ve Doğrula'),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: () => setState(() => showSettings = !showSettings),
              child: Text(showSettings ? 'Ayarları gizle' : 'Ayarlar'),
            ),
          ],
        ),
        if (showSettings) ...[
          Padding(
            padding: const EdgeInsets.all(8),
            child: TextField(
              controller: macCtl,
              decoration: const InputDecoration(
                labelText: 'MAC (isteğe bağlı) AA:BB:CC:DD:EE:FF',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: TextField(
              controller: nsUrlCtl,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Nightscout adresi (https://...)',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: TextField(
              controller: nsSecretCtl,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'API_SECRET',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          SwitchListTile(
            dense: true,
            title: const Text("Nightscout'a yükle (sadece son 20 dk)"),
            value: nsEnabled,
            onChanged: (v) => setState(() => nsEnabled = v),
          ),
        ],
        const Divider(height: 1),
        Expanded(
          child: ListView.builder(
            reverse: true,
            itemCount: shown,
            itemBuilder: (_, i) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              child: Text(log[log.length - 1 - i],
                  style: const TextStyle(fontSize: 11, fontFamily: 'Courier')),
            ),
          ),
        ),
      ]),
    );
  }
}
